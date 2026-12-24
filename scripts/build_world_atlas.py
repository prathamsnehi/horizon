#!/usr/bin/env python3
"""Build Horizon's offline World Atlas GeoJSON + LZFSE data pack.

Generates three MapKit-safe, LZFSE-compressed GeoJSON files under
`ios/horizon/Resources/WorldAtlas/`:
  - us_states.geojson.lzfse      (US Census 5m 50 states + DC, 51 features)
  - us_regions.geojson.lzfse     (4 official US Census Regions dissolved from states)
  - world_countries.geojson.lzfse (Natural Earth 50m countries w/ ISO_A2_EH fix)

Simplification runs in equal-area Sinusoidal kilometers using GEOS topological
`coverage_simplify`, keeping true-distance fidelity consistent from the equator
to the Arctic while eliminating sliver gaps across shared borders.

Dependencies: shapely >= 2.0, numpy, pyshp, plus macOS `swift` for Apple-native
LZFSE compression (auto-detected via `swift` on macOS or `mac swift` on OrbStack).
"""

from __future__ import annotations

import argparse
import io
import json
import math
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path
from typing import Any

import numpy as np
import shapefile
import shapely
from shapely.affinity import scale, translate
from shapely.geometry import MultiPolygon, Point, Polygon, shape
from shapely.geometry.polygon import orient
from shapely.ops import polylabel, unary_union

CENSUS_STATES_URL = "https://www2.census.gov/geo/tiger/GENZ2023/shp/cb_2023_us_state_5m.zip"
NATURAL_EARTH_URL = "https://naciscdn.org/naturalearth/50m/cultural/ne_50m_admin_0_countries.zip"

# Official US Census Bureau 4 Regions -> 50 States + DC (51 total)
US_CENSUS_REGIONS: dict[str, tuple[str, tuple[str, ...]]] = {
    "US-NE": ("Northeast", ("CT", "ME", "MA", "NH", "NJ", "NY", "PA", "RI", "VT")),
    "US-MW": ("Midwest", ("IL", "IN", "IA", "KS", "MI", "MN", "MO", "NE", "ND", "OH", "SD", "WI")),
    "US-S": (
        "South",
        ("AL", "AR", "DE", "DC", "FL", "GA", "KY", "LA", "MD", "MS", "NC", "OK", "SC", "TN", "TX", "VA", "WV"),
    ),
    "US-W": ("West", ("AK", "AZ", "CA", "CO", "HI", "ID", "MT", "NV", "NM", "OR", "UT", "WA", "WY")),
}

STATE_TO_REGION: dict[str, str] = {
    state: region_id
    for region_id, (_, states) in US_CENSUS_REGIONS.items()
    for state in states
}

# Curated visual label anchors (lat, lon)
CURATED_LABELS: dict[str, tuple[float, float]] = {
    "US-W": (39.5, -114.5),   # Contiguous West over NV/UT, never in the Pacific
    "US-AK": (64.2, -152.5),  # Interior Alaska
    "US-HI": (20.8, -156.5),  # Maui / central Hawaiian archipelago
    "US-MI": (44.3, -84.6),   # Lower Peninsula
}

# Clean UI names for countries where Natural Earth NAME is overly verbose
COUNTRY_NAME_OVERRIDES: dict[str, str] = {
    "US": "United States",
}

# Natural Earth features lacking both ISO_A2 and ISO_A2_EH that otherwise create
# blank holes in neighboring countries unless merged into their geographic ISO territory.
UNRECOGNIZED_MERGES: dict[str, str] = {
    "Northern Cyprus": "CY",
    "Somaliland": "SO",
}

TARGET_QUESTS_ADMIN1 = 10
TARGET_QUESTS_MACRO_REGION = 28
TARGET_QUESTS_US = 65
TARGET_QUESTS_COUNTRY = 12

MAX_LON = 179.9999
MAX_LAT = 85.0
KM_PER_DEG = 111.32
METERS_PER_DEG_LAT = 111_320.0

# Equal-area Sinusoidal-km Visvalingam-Whyatt coverage simplification tolerances:
# ~2.4 km VW (~1.5 km max deviation) for states, ~4.5 km VW for regions,
# ~14.5 km VW (~7 km max deviation) for world countries.
STATE_TOLERANCE_KM = 2.4
REGION_TOLERANCE_KM = 4.5
WORLD_TOLERANCE_KM = 14.5

# True km^2 noise-islet pruning thresholds (never drops a feature's largest landmass)
STATE_MIN_ISLET_KM2 = 30.0
REGION_MIN_ISLET_KM2 = 80.0
WORLD_MIN_ISLET_KM2 = 500.0
WORLD_ISLAND_NATION_MIN_ISLET_KM2 = 25.0
WORLD_ISLAND_NATION_AREA_CUTOFF_KM2 = 50_000.0


def fetch_or_load_zip(url: str, cache_path: Path) -> Path:
    if cache_path.exists() and cache_path.stat().st_size > 0:
        return cache_path
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    print(f"Downloading {url} -> {cache_path}")
    req = urllib.request.Request(url, headers={"User-Agent": "HorizonWorldAtlasBuilder/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp, cache_path.open("wb") as out:
        shutil.copyfileobj(resp, out)
    return cache_path


def read_shapefile_zip(zip_path: Path) -> list[shapefile.ShapeRecord]:
    with zipfile.ZipFile(zip_path) as zf:
        shp_candidates = [n for n in zf.namelist() if n.endswith(".shp")]
        if not shp_candidates:
            raise ValueError(f"No .shp found in {zip_path}")
        base = shp_candidates[0][:-4]
        reader = shapefile.Reader(
            shp=io.BytesIO(zf.read(base + ".shp")),
            dbf=io.BytesIO(zf.read(base + ".dbf")),
            shx=io.BytesIO(zf.read(base + ".shx")),
        )
        return list(reader.iterShapeRecords())


def extract_polygons(geom: shapely.Geometry | None) -> list[Polygon]:
    if geom is None or geom.is_empty:
        return []
    if isinstance(geom, Polygon):
        return [geom] if geom.area > 0 else []
    if isinstance(geom, MultiPolygon):
        return [p for p in geom.geoms if not p.is_empty and p.area > 0]
    if hasattr(geom, "geoms"):
        out: list[Polygon] = []
        for sub in geom.geoms:
            out.extend(extract_polygons(sub))
        return out
    return []


def as_polygonal(geom: shapely.Geometry) -> Polygon | MultiPolygon:
    polys = extract_polygons(shapely.make_valid(geom))
    if not polys:
        raise ValueError("Geometry has no polygonal area")
    return MultiPolygon(polys) if len(polys) > 1 else polys[0]


def to_sinusoidal_km(geom: shapely.Geometry) -> Polygon | MultiPolygon:
    clipped = shapely.clip_by_rect(shapely.make_valid(geom), -180.0, -MAX_LAT, 180.0, MAX_LAT)

    def _fwd(coords: np.ndarray) -> np.ndarray:
        lat = np.clip(coords[:, 1], -MAX_LAT, MAX_LAT)
        x = coords[:, 0] * np.cos(np.radians(lat)) * KM_PER_DEG
        y = lat * KM_PER_DEG
        return np.column_stack([x, y])

    return as_polygonal(shapely.transform(as_polygonal(clipped), _fwd))


def from_sinusoidal_km(geom: shapely.Geometry) -> Polygon | MultiPolygon:
    def _inv(coords: np.ndarray) -> np.ndarray:
        lat = np.clip(coords[:, 1] / KM_PER_DEG, -MAX_LAT, MAX_LAT)
        cos_lat = np.maximum(np.cos(np.radians(lat)), 1e-6)
        lon = np.clip(coords[:, 0] / (cos_lat * KM_PER_DEG), -MAX_LON, MAX_LON)
        return np.column_stack([lon, lat])

    return as_polygonal(shapely.transform(as_polygonal(geom), _inv))


def prune_islets_km2(geom: shapely.Geometry, min_km2: float) -> Polygon | MultiPolygon:
    polys = extract_polygons(geom)
    if len(polys) <= 1:
        return polys[0]
    largest = max(polys, key=lambda p: p.area)
    kept = [p for p in polys if p is largest or p.area >= min_km2]
    return MultiPolygon(kept) if len(kept) > 1 else kept[0]


def geodesic_area_score(poly: Polygon) -> float:
    lat = max(-MAX_LAT, min(MAX_LAT, poly.centroid.y))
    return poly.area * max(0.05, math.cos(math.radians(lat)))


def _unwrap_ring_coords(coords: list[tuple[float, float]]) -> list[tuple[float, float]]:
    return [((x + 360.0) if x < 0.0 else x, y) for x, y in coords]


def _ring_crosses_antimeridian(coords: list[tuple[float, float]]) -> bool:
    for i in range(len(coords) - 1):
        if abs(coords[i + 1][0] - coords[i][0]) > 180.0:
            return True
    return False


def _split_if_wide_or_crossing(poly: Polygon) -> list[Polygon]:
    ext_coords = list(poly.exterior.coords)
    has_jump = _ring_crosses_antimeridian(ext_coords) or any(
        _ring_crosses_antimeridian(list(r.coords)) for r in poly.interiors
    )
    if has_jump:
        unwrapped = Polygon(
            _unwrap_ring_coords(ext_coords),
            [_unwrap_ring_coords(list(r.coords)) for r in poly.interiors],
        )
        unwrapped = shapely.make_valid(unwrapped)
        east_part = shapely.clip_by_rect(unwrapped, 0.0, -MAX_LAT, MAX_LON, MAX_LAT)
        west_part_shifted = shapely.clip_by_rect(unwrapped, 180.0001, -MAX_LAT, 360.0, MAX_LAT)
        west_polys = [
            translate(p, xoff=-360.0) for p in extract_polygons(west_part_shifted)
        ]
        pieces = extract_polygons(east_part) + west_polys
    else:
        clipped = shapely.clip_by_rect(shapely.make_valid(poly), -MAX_LON, -MAX_LAT, MAX_LON, MAX_LAT)
        pieces = extract_polygons(clipped)

    # Split any piece still spanning >= 179 deg of longitude (e.g. Antarctica across
    # -180..+180) into 3 longitude bands so every ring has maxLon - minLon <= 120 deg.
    final_pieces: list[Polygon] = []
    for piece in pieces:
        minx, _, maxx, _ = piece.bounds
        if maxx - minx >= 179.0:
            for band_min, band_max in ((-MAX_LON, -60.0), (-60.0, 60.0), (60.0, MAX_LON)):
                band = shapely.clip_by_rect(piece, band_min, -MAX_LAT, band_max, MAX_LAT)
                final_pieces.extend(extract_polygons(band))
        else:
            final_pieces.append(piece)
    return final_pieces


def _round_clamp_ring(coords: list[tuple[float, float]]) -> list[list[float]] | None:
    cleaned: list[list[float]] = []
    for x, y in coords:
        rx = max(-MAX_LON, min(MAX_LON, round(float(x), 4)))
        ry = max(-MAX_LAT, min(MAX_LAT, round(float(y), 4)))
        if not cleaned or cleaned[-1][0] != rx or cleaned[-1][1] != ry:
            cleaned.append([rx, ry])
    if len(cleaned) < 3:
        return None
    if cleaned[0] != cleaned[-1]:
        cleaned.append(cleaned[0][:])
    if len(cleaned) < 4:
        return None
    area2 = 0.0
    for i in range(len(cleaned) - 1):
        area2 += cleaned[i][0] * cleaned[i + 1][1] - cleaned[i + 1][0] * cleaned[i][1]
    if abs(area2) < 1e-10:
        return None
    return cleaned


def sanitize_wgs84_geometry(geom: shapely.Geometry) -> list[list[list[list[float]]]]:
    """Return RFC 7946 MultiPolygon coordinate rings sanitized for MapKit 3D globe."""
    split_polys: list[Polygon] = []
    for poly in extract_polygons(shapely.make_valid(geom)):
        split_polys.extend(_split_if_wide_or_crossing(poly))

    rings_out: list[list[list[list[float]]]] = []
    for poly in split_polys:
        oriented = orient(poly, sign=1.0)
        ext = _round_clamp_ring(list(oriented.exterior.coords))
        if ext is None:
            continue
        poly_rings = [ext]
        for interior in oriented.interiors:
            hole = _round_clamp_ring(list(interior.coords))
            if hole is not None:
                poly_rings.append(hole)
        rings_out.append(poly_rings)

    if not rings_out:
        raise ValueError("Sanitization produced zero valid polygons")
    return rings_out


def rings_to_shapely_polys(poly_rings: list[list[list[list[float]]]]) -> list[Polygon]:
    out: list[Polygon] = []
    for rings in poly_rings:
        p = Polygon(rings[0], rings[1:])
        if not p.is_valid:
            p = shapely.make_valid(p)
        out.extend(extract_polygons(p))
    return out


def compute_label_and_span(
    feature_id: str,
    poly_rings: list[list[list[list[float]]]],
) -> tuple[float, float, int, list[float]]:
    """Compute (labelLat, labelLon, spanMeters, bbox[minLat,maxLat,minLon,maxLon])."""
    min_lat = math.inf
    max_lat = -math.inf
    min_lon = math.inf
    max_lon = -math.inf
    for rings in poly_rings:
        for ring in rings:
            for lon, lat in ring:
                if lat < min_lat:
                    min_lat = lat
                if lat > max_lat:
                    max_lat = lat
                if lon < min_lon:
                    min_lon = lon
                if lon > max_lon:
                    max_lon = lon
    bbox = [round(min_lat, 4), round(max_lat, 4), round(min_lon, 4), round(max_lon, 4)]

    polys = rings_to_shapely_polys(poly_rings)
    main_poly = max(polys, key=geodesic_area_score)

    if feature_id in CURATED_LABELS:
        label_lat, label_lon = CURATED_LABELS[feature_id]
    else:
        mid_lat = max(-MAX_LAT, min(MAX_LAT, main_poly.centroid.y))
        cos_lat = max(0.08, math.cos(math.radians(mid_lat)))
        scaled = scale(main_poly, xfact=cos_lat, yfact=1.0, origin=(0.0, 0.0))
        tol = max(0.001, math.sqrt(scaled.area) * 0.01)
        pt = polylabel(scaled, tolerance=tol)
        label_lon = round(pt.x / cos_lat, 4)
        label_lat = round(pt.y, 4)
        if not main_poly.covers(Point(label_lon, label_lat)):
            rp = main_poly.representative_point()
            label_lon = round(rp.x, 4)
            label_lat = round(rp.y, 4)

    label_pt = Point(label_lon, label_lat)
    span_poly = next((p for p in polys if p.covers(label_pt)), main_poly)
    if geodesic_area_score(span_poly) < geodesic_area_score(main_poly) * 0.25:
        span_poly = main_poly

    p_minx, _, p_maxx, _ = span_poly.bounds
    cos_ref = max(0.08, math.cos(math.radians(label_lat)))
    span_meters = max(1_000, int(round((p_maxx - p_minx) * METERS_PER_DEG_LAT * cos_ref)))

    return round(label_lat, 4), round(label_lon, 4), span_meters, bbox


def make_feature(
    feature_id: str,
    level: str,
    name: str,
    parent_id: str | None,
    target_quests: int,
    poly_rings: list[list[list[list[float]]]],
) -> dict[str, Any]:
    label_lat, label_lon, span_meters, bbox = compute_label_and_span(feature_id, poly_rings)
    geometry: dict[str, Any]
    if len(poly_rings) == 1:
        geometry = {"type": "Polygon", "coordinates": poly_rings[0]}
    else:
        geometry = {"type": "MultiPolygon", "coordinates": poly_rings}

    return {
        "type": "Feature",
        "properties": {
            "id": feature_id,
            "level": level,
            "name": name,
            "parentID": parent_id,
            "labelLat": label_lat,
            "labelLon": label_lon,
            "spanMeters": span_meters,
            "bbox": bbox,
            "targetQuests": target_quests,
        },
        "geometry": geometry,
    }


def validate_collection(collection: dict[str, Any], expected_level: str) -> dict[str, int]:
    features = collection["features"]
    seen_ids: set[str] = set()
    total_polys = 0
    total_rings = 0
    total_coords = 0

    for feat in features:
        props = feat["properties"]
        fid = props["id"]
        assert isinstance(fid, str) and fid, f"Invalid id: {fid!r}"
        assert fid not in seen_ids, f"Duplicate feature id: {fid}"
        seen_ids.add(fid)
        assert props["level"] == expected_level, f"{fid}: unexpected level {props['level']}"
        assert isinstance(props["name"], str) and props["name"], f"{fid}: empty name"
        assert props["spanMeters"] > 0, f"{fid}: non-positive spanMeters"
        assert props["targetQuests"] > 0, f"{fid}: non-positive targetQuests"
        assert math.isfinite(props["labelLat"]) and -MAX_LAT <= props["labelLat"] <= MAX_LAT
        assert math.isfinite(props["labelLon"]) and -MAX_LON <= props["labelLon"] <= MAX_LON

        bbox = props["bbox"]
        assert len(bbox) == 4, f"{fid}: bad bbox {bbox}"
        b_min_lat, b_max_lat, b_min_lon, b_max_lon = bbox
        assert b_min_lat <= b_max_lat and b_min_lon <= b_max_lon, f"{fid}: inverted bbox {bbox}"

        geom = feat["geometry"]
        if geom["type"] == "Polygon":
            polys = [geom["coordinates"]]
        elif geom["type"] == "MultiPolygon":
            polys = geom["coordinates"]
        else:
            raise AssertionError(f"{fid}: unsupported geometry type {geom['type']}")

        assert len(polys) >= 1, f"{fid}: empty geometry"
        total_polys += len(polys)

        label_pt = Point(props["labelLon"], props["labelLat"])
        shapely_polys = rings_to_shapely_polys(polys)
        assert any(p.covers(label_pt) for p in shapely_polys), (
            f"{fid}: label ({props['labelLat']}, {props['labelLon']}) does not land inside geometry"
        )

        for poly in polys:
            assert len(poly) >= 1, f"{fid}: empty polygon rings"
            for ring in poly:
                total_rings += 1
                assert len(ring) >= 4, f"{fid}: ring has < 4 coords"
                assert ring[0] == ring[-1], f"{fid}: ring not closed"
                lons = [c[0] for c in ring]
                lats = [c[1] for c in ring]
                total_coords += len(ring)

                for lon, lat in ring:
                    assert math.isfinite(lon) and math.isfinite(lat), f"{fid}: non-finite coord"
                    assert -MAX_LON <= lon <= MAX_LON, f"{fid}: lon out of safe bounds: {lon}"
                    assert -MAX_LAT <= lat <= MAX_LAT, f"{fid}: lat out of safe bounds: {lat}"
                    assert b_min_lat - 1e-4 <= lat <= b_max_lat + 1e-4, f"{fid}: lat outside bbox"
                    assert b_min_lon - 1e-4 <= lon <= b_max_lon + 1e-4, f"{fid}: lon outside bbox"

                lon_span = max(lons) - min(lons)
                assert lon_span < 180.0, f"{fid}: ring lon span >= 180 ({lon_span:.4f})"
                for i in range(len(lons) - 1):
                    jump = abs(lons[i + 1] - lons[i])
                    assert jump < 180.0, f"{fid}: antimeridian jump >= 180 ({jump:.4f})"

    return {
        "features": len(features),
        "polygons": total_polys,
        "rings": total_rings,
        "coords": total_coords,
    }


def build_us_states_and_regions(
    census_zip: Path,
) -> tuple[dict[str, Any], dict[str, Any]]:
    records = read_shapefile_zip(census_zip)
    state_records = sorted(
        [r for r in records if str(r.record["STUSPS"]).strip() in STATE_TO_REGION],
        key=lambda r: str(r.record["STUSPS"]).strip(),
    )
    assert len(state_records) == 51, f"Expected 51 US states+DC, got {len(state_records)}"

    states_km = [to_sinusoidal_km(shape(r.shape.__geo_interface__)) for r in state_records]
    assert shapely.coverage_is_valid(states_km), "Census 5m states failed Sinusoidal coverage validation"

    simplified_states_km = list(
        shapely.coverage_simplify(states_km, tolerance=STATE_TOLERANCE_KM)
    )

    state_features: list[dict[str, Any]] = []
    region_state_geoms_km: dict[str, list[shapely.Geometry]] = {
        rid: [] for rid in US_CENSUS_REGIONS
    }

    for rec, simp_km in zip(state_records, simplified_states_km):
        usps = str(rec.record["STUSPS"]).strip()
        name = str(rec.record["NAME"]).strip()
        region_id = STATE_TO_REGION[usps]
        feature_id = f"US-{usps}"

        region_state_geoms_km[region_id].append(simp_km)
        pruned_km = prune_islets_km2(simp_km, STATE_MIN_ISLET_KM2)
        poly_rings = sanitize_wgs84_geometry(from_sinusoidal_km(pruned_km))
        state_features.append(
            make_feature(
                feature_id=feature_id,
                level="admin1",
                name=name,
                parent_id=region_id,
                target_quests=TARGET_QUESTS_ADMIN1,
                poly_rings=poly_rings,
            )
        )

    # Topologically dissolve the exact same Census state polygons into 4 Census Regions
    dissolved_regions_km = [
        as_polygonal(unary_union(region_state_geoms_km[rid]))
        for rid in US_CENSUS_REGIONS
    ]
    for rid, diss in zip(US_CENSUS_REGIONS, dissolved_regions_km):
        holes = sum(len(p.interiors) for p in extract_polygons(diss))
        assert holes == 0, f"Dissolved region {rid} has unexpected interior sliver holes ({holes})"

    simplified_regions_km = list(
        shapely.coverage_simplify(dissolved_regions_km, tolerance=REGION_TOLERANCE_KM)
    )

    region_features: list[dict[str, Any]] = []
    for (region_id, (region_name, _)), reg_km in zip(US_CENSUS_REGIONS.items(), simplified_regions_km):
        pruned_km = prune_islets_km2(reg_km, REGION_MIN_ISLET_KM2)
        poly_rings = sanitize_wgs84_geometry(from_sinusoidal_km(pruned_km))
        region_features.append(
            make_feature(
                feature_id=region_id,
                level="macroRegion",
                name=region_name,
                parent_id="US",
                target_quests=TARGET_QUESTS_MACRO_REGION,
                poly_rings=poly_rings,
            )
        )

    return (
        {"type": "FeatureCollection", "features": state_features},
        {"type": "FeatureCollection", "features": region_features},
    )


def build_world_countries(ne_zip: Path) -> dict[str, Any]:
    records = read_shapefile_zip(ne_zip)
    world_km = [to_sinusoidal_km(shape(r.shape.__geo_interface__)) for r in records]
    assert shapely.coverage_is_valid(world_km), "Natural Earth 50m failed Sinusoidal coverage validation"

    simplified_all_km = list(
        shapely.coverage_simplify(world_km, tolerance=WORLD_TOLERANCE_KM)
    )

    grouped_geoms_km: dict[str, list[shapely.Geometry]] = {}
    grouped_names: dict[str, str] = {}

    for rec, simp_km in zip(records, simplified_all_km):
        iso_a2 = str(rec.record["ISO_A2"]).strip()
        iso_eh = str(rec.record["ISO_A2_EH"]).strip()
        admin = str(rec.record["ADMIN"]).strip()
        name = str(rec.record["NAME"]).strip()

        eff_iso = iso_eh if iso_a2 in ("-99", "") else iso_a2
        if eff_iso in ("-99", ""):
            if admin in UNRECOGNIZED_MERGES:
                eff_iso = UNRECOGNIZED_MERGES[admin]
            else:
                continue  # Skip indeterminate non-ISO strips (e.g. Siachen Glacier)

        grouped_geoms_km.setdefault(eff_iso, []).append(simp_km)
        if eff_iso not in grouped_names or str(rec.record["TYPE"]).strip() in ("Country", "Sovereign country"):
            grouped_names[eff_iso] = COUNTRY_NAME_OVERRIDES.get(eff_iso, name)

    country_features: list[dict[str, Any]] = []
    for iso in sorted(grouped_geoms_km):
        merged_km = as_polygonal(unary_union(grouped_geoms_km[iso]))
        min_islet_km2 = (
            WORLD_ISLAND_NATION_MIN_ISLET_KM2
            if merged_km.area < WORLD_ISLAND_NATION_AREA_CUTOFF_KM2
            else WORLD_MIN_ISLET_KM2
        )
        pruned_km = prune_islets_km2(merged_km, min_islet_km2)
        poly_rings = sanitize_wgs84_geometry(from_sinusoidal_km(pruned_km))
        target_quests = TARGET_QUESTS_US if iso == "US" else TARGET_QUESTS_COUNTRY
        country_features.append(
            make_feature(
                feature_id=iso,
                level="country",
                name=grouped_names[iso],
                parent_id=None,
                target_quests=target_quests,
                poly_rings=poly_rings,
            )
        )

    return {"type": "FeatureCollection", "features": country_features}


def _find_swift_cmd() -> list[str]:
    if shutil.which("swift"):
        return ["swift"]
    if shutil.which("mac"):
        return ["mac", "swift"]
    raise RuntimeError("Neither `swift` nor `mac swift` found on PATH for LZFSE compression")


def compress_lzfse_bytes(raw: bytes) -> bytes:
    """Compress raw GeoJSON bytes using Foundation's native NSData.compressed(using: .lzfse)."""
    swift_code = (
        "import Foundation; "
        "let raw = FileHandle.standardInput.readDataToEndOfFile(); "
        "let comp = try (raw as NSData).compressed(using: .lzfse) as Data; "
        "FileHandle.standardOutput.write(comp)"
    )
    proc = subprocess.run(
        _find_swift_cmd() + ["-e", swift_code],
        input=raw,
        stdout=subprocess.PIPE,
        check=True,
    )
    return proc.stdout


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Build Horizon offline World Atlas GeoJSON + LZFSE pack.")
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=Path(tempfile.gettempdir()) / "horizon_world_atlas_raw",
        help="Directory for cached public-domain source zip archives.",
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=repo_root / "ios" / "horizon" / "Resources" / "WorldAtlas",
        help="Output directory for *.geojson.lzfse files.",
    )
    parser.add_argument(
        "--raw-dir",
        type=Path,
        default=None,
        help="Optional directory to emit uncompressed *.geojson files for inspection or separate compression.",
    )
    parser.add_argument(
        "--skip-lzfse",
        action="store_true",
        help="Only emit uncompressed *.geojson files into --raw-dir (skip Swift LZFSE step).",
    )
    args = parser.parse_args()

    census_zip = fetch_or_load_zip(CENSUS_STATES_URL, args.cache_dir / "cb_2023_us_state_5m.zip")
    ne_zip = fetch_or_load_zip(NATURAL_EARTH_URL, args.cache_dir / "ne_50m_admin_0_countries.zip")

    us_states, us_regions = build_us_states_and_regions(census_zip)
    world_countries = build_world_countries(ne_zip)

    datasets = [
        ("us_states", "admin1", us_states),
        ("us_regions", "macroRegion", us_regions),
        ("world_countries", "country", world_countries),
    ]

    args.out_dir.mkdir(parents=True, exist_ok=True)
    if args.raw_dir is not None:
        args.raw_dir.mkdir(parents=True, exist_ok=True)

    total_raw = 0
    total_lzfse = 0

    for stem, level, collection in datasets:
        stats = validate_collection(collection, level)
        encoded = json.dumps(collection, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        total_raw += len(encoded)
        if args.raw_dir is not None:
            (args.raw_dir / f"{stem}.geojson").write_bytes(encoded)
        print(
            f"{stem:16s} | features={stats['features']:3d} | polys={stats['polygons']:4d} "
            f"| coords={stats['coords']:6d} | raw={len(encoded)/1024:6.1f} KB"
        )
        if not args.skip_lzfse:
            compressed = compress_lzfse_bytes(encoded)
            dst = args.out_dir / f"{stem}.geojson.lzfse"
            dst.write_bytes(compressed)
            total_lzfse += len(compressed)
            print(f"  -> {dst.name:30s} {len(compressed)/1024:6.1f} KB ({len(compressed)} bytes)")

    print(f"Total uncompressed GeoJSON: {total_raw/1024:.1f} KB")
    if not args.skip_lzfse:
        print(f"Total LZFSE compressed:     {total_lzfse/1024:.1f} KB ({total_lzfse} bytes)")
        if total_lzfse > 300 * 1024:
            print("ERROR: Total LZFSE size exceeds 300 KB budget!", file=sys.stderr)
            return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
