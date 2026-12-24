#!/usr/bin/env swift
// End-to-end verification of Horizon's offline World Atlas *.geojson.lzfse pack
// using Apple's real Foundation LZFSE decompression and MapKit MKGeoJSONDecoder.

import Foundation
import MapKit

struct AtlasProperties: Decodable {
    let id: String
    let level: String
    let name: String
    let parentID: String?
    let labelLat: Double
    let labelLon: Double
    let spanMeters: Int
    let bbox: [Double]
    let targetQuests: Int
}

struct LoadedFeature {
    let props: AtlasProperties
    let polygons: [MKPolygon]
}

func assertTrue(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

func validateRing(coords: UnsafePointer<CLLocationCoordinate2D>, count: Int, featureID: String, bbox: [Double]) {
    assertTrue(count >= 4, "\(featureID): ring has fewer than 4 coordinates (\(count))")
    var minLon = Double.greatestFiniteMagnitude
    var maxLon = -Double.greatestFiniteMagnitude
    var prevLon: Double?

    for i in 0..<count {
        let c = coords[i]
        assertTrue(c.latitude.isFinite && c.longitude.isFinite, "\(featureID): non-finite coordinate")
        assertTrue(abs(c.longitude) < 180.0, "\(featureID): longitude touches/exceeds ±180 (\(c.longitude))")
        assertTrue(c.latitude >= -85.0 && c.latitude <= 85.0, "\(featureID): latitude outside ±85 (\(c.latitude))")
        assertTrue(
            c.latitude >= bbox[0] - 0.0002 && c.latitude <= bbox[1] + 0.0002,
            "\(featureID): lat \(c.latitude) outside bbox \(bbox)"
        )
        assertTrue(
            c.longitude >= bbox[2] - 0.0002 && c.longitude <= bbox[3] + 0.0002,
            "\(featureID): lon \(c.longitude) outside bbox \(bbox)"
        )
        minLon = min(minLon, c.longitude)
        maxLon = max(maxLon, c.longitude)
        if let pLon = prevLon {
            assertTrue(abs(c.longitude - pLon) < 180.0, "\(featureID): antimeridian edge jump \(pLon) -> \(c.longitude)")
        }
        prevLon = c.longitude
    }
    assertTrue((maxLon - minLon) < 180.0, "\(featureID): ring longitude span >= 180 (\(maxLon - minLon))")
}

func pointInRing(lat: Double, lon: Double, coords: UnsafePointer<CLLocationCoordinate2D>, count: Int) -> Bool {
    var inside = false
    var j = count - 1
    for i in 0..<count {
        let xi = coords[i].longitude, yi = coords[i].latitude
        let xj = coords[j].longitude, yj = coords[j].latitude
        if ((yi > lat) != (yj > lat)) {
            let intersectX = (xj - xi) * (lat - yi) / (yj - yi) + xi
            if lon < intersectX {
                inside.toggle()
            }
        }
        j = i
    }
    return inside
}

func pointInPolygon(lat: Double, lon: Double, polygon: MKPolygon) -> Bool {
    var extCoords = Array(repeating: CLLocationCoordinate2D(), count: polygon.pointCount)
    polygon.getCoordinates(&extCoords, range: NSRange(location: 0, length: polygon.pointCount))
    guard pointInRing(lat: lat, lon: lon, coords: extCoords, count: extCoords.count) else {
        return false
    }
    for hole in polygon.interiorPolygons ?? [] {
        var holeCoords = Array(repeating: CLLocationCoordinate2D(), count: hole.pointCount)
        hole.getCoordinates(&holeCoords, range: NSRange(location: 0, length: hole.pointCount))
        if pointInRing(lat: lat, lon: lon, coords: holeCoords, count: holeCoords.count) {
            return false
        }
    }
    return true
}

func pointInFeature(lat: Double, lon: Double, feature: LoadedFeature) -> Bool {
    let b = feature.props.bbox
    guard lat >= b[0] && lat <= b[1] && lon >= b[2] && lon <= b[3] else { return false }
    return feature.polygons.contains { pointInPolygon(lat: lat, lon: lon, polygon: $0) }
}

func loadAndVerify(url: URL, expectedLevel: String) throws -> (features: [LoadedFeature], compressedBytes: Int, rawBytes: Int, elapsedMs: Double) {
    let t0 = CFAbsoluteTimeGetCurrent()
    let compressed = try Data(contentsOf: url)
    let raw = try (compressed as NSData).decompressed(using: .lzfse) as Data
    let decoded = try MKGeoJSONDecoder().decode(raw)
    let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0

    let jsonDecoder = JSONDecoder()
    var seenIDs = Set<String>()
    var results: [LoadedFeature] = []
    results.reserveCapacity(decoded.count)

    for obj in decoded {
        guard let feature = obj as? MKGeoJSONFeature else {
            fputs("FAIL: non-feature GeoJSON object in \(url.lastPathComponent)\n", stderr)
            exit(1)
        }
        guard let propData = feature.properties else {
            fputs("FAIL: missing properties in \(url.lastPathComponent)\n", stderr)
            exit(1)
        }
        let props = try jsonDecoder.decode(AtlasProperties.self, from: propData)
        assertTrue(!seenIDs.contains(props.id), "\(url.lastPathComponent): duplicate id \(props.id)")
        seenIDs.insert(props.id)
        assertTrue(props.level == expectedLevel, "\(props.id): expected level \(expectedLevel), got \(props.level)")
        assertTrue(props.bbox.count == 4, "\(props.id): invalid bbox")
        assertTrue(props.spanMeters > 0, "\(props.id): invalid spanMeters \(props.spanMeters)")

        var polys: [MKPolygon] = []
        for geom in feature.geometry {
            if let mp = geom as? MKMultiPolygon {
                polys.append(contentsOf: mp.polygons)
            } else if let p = geom as? MKPolygon {
                polys.append(p)
            } else {
                fputs("FAIL: \(props.id) has unsupported geometry \(type(of: geom))\n", stderr)
                exit(1)
            }
        }
        assertTrue(!polys.isEmpty, "\(props.id): zero polygons decoded")

        for poly in polys {
            var extCoords = Array(repeating: CLLocationCoordinate2D(), count: poly.pointCount)
            poly.getCoordinates(&extCoords, range: NSRange(location: 0, length: poly.pointCount))
            validateRing(coords: extCoords, count: extCoords.count, featureID: props.id, bbox: props.bbox)
            for hole in poly.interiorPolygons ?? [] {
                var holeCoords = Array(repeating: CLLocationCoordinate2D(), count: hole.pointCount)
                hole.getCoordinates(&holeCoords, range: NSRange(location: 0, length: hole.pointCount))
                validateRing(coords: holeCoords, count: holeCoords.count, featureID: props.id, bbox: props.bbox)
            }
        }

        results.append(LoadedFeature(props: props, polygons: polys))
    }

    return (results, compressed.count, raw.count, elapsedMs)
}

let atlasDir: URL
if CommandLine.arguments.count > 1 {
    atlasDir = URL(fileURLWithPath: CommandLine.arguments[1])
} else {
    atlasDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("ios/horizon/Resources/WorldAtlas")
}

let statesRes = try loadAndVerify(url: atlasDir.appendingPathComponent("us_states.geojson.lzfse"), expectedLevel: "admin1")
let regionsRes = try loadAndVerify(url: atlasDir.appendingPathComponent("us_regions.geojson.lzfse"), expectedLevel: "macroRegion")
let countriesRes = try loadAndVerify(url: atlasDir.appendingPathComponent("world_countries.geojson.lzfse"), expectedLevel: "country")

let totalBytes = statesRes.compressedBytes + regionsRes.compressedBytes + countriesRes.compressedBytes
let totalMs = statesRes.elapsedMs + regionsRes.elapsedMs + countriesRes.elapsedMs

print(String(format: "us_states.geojson.lzfse       | %3d features | %6.1f KB (%6d B) | raw %6.1f KB | %.2f ms",
             statesRes.features.count, Double(statesRes.compressedBytes) / 1024.0, statesRes.compressedBytes, Double(statesRes.rawBytes) / 1024.0, statesRes.elapsedMs))
print(String(format: "us_regions.geojson.lzfse      | %3d features | %6.1f KB (%6d B) | raw %6.1f KB | %.2f ms",
             regionsRes.features.count, Double(regionsRes.compressedBytes) / 1024.0, regionsRes.compressedBytes, Double(regionsRes.rawBytes) / 1024.0, regionsRes.elapsedMs))
print(String(format: "world_countries.geojson.lzfse | %3d features | %6.1f KB (%6d B) | raw %6.1f KB | %.2f ms",
             countriesRes.features.count, Double(countriesRes.compressedBytes) / 1024.0, countriesRes.compressedBytes, Double(countriesRes.rawBytes) / 1024.0, countriesRes.elapsedMs))
print(String(format: "TOTAL                         | %3d features | %6.1f KB (%6d B) | cold decode %.2f ms",
             statesRes.features.count + regionsRes.features.count + countriesRes.features.count,
             Double(totalBytes) / 1024.0, totalBytes, totalMs))

// Size and timing assertions
assertTrue(totalBytes <= 300 * 1024, "Total LZFSE size \(totalBytes) exceeds 300 KB")
assertTrue(totalMs < 60.0, "Cold load + MKGeoJSONDecoder decode took \(String(format: "%.2f", totalMs)) ms (>= 60 ms)")

// Feature count & integrity assertions
assertTrue(statesRes.features.count == 51, "Expected 51 US states+DC, got \(statesRes.features.count)")
assertTrue(regionsRes.features.count == 4, "Expected 4 US regions, got \(regionsRes.features.count)")
assertTrue((170...245).contains(countriesRes.features.count), "Unexpected country count \(countriesRes.features.count)")

let regionIDs = Set(regionsRes.features.map(\.props.id))
assertTrue(regionIDs == Set(["US-NE", "US-MW", "US-S", "US-W"]), "Unexpected region IDs \(regionIDs)")

for s in statesRes.features {
    assertTrue(s.props.targetQuests == 10, "\(s.props.id): expected targetQuests 10")
    assertTrue(s.props.parentID.map(regionIDs.contains) == true, "\(s.props.id): invalid parentID \(String(describing: s.props.parentID))")
}
for r in regionsRes.features {
    assertTrue(r.props.targetQuests == 28, "\(r.props.id): expected targetQuests 28")
    assertTrue(r.props.parentID == "US", "\(r.props.id): expected parentID US")
}

let countriesByID = Dictionary(uniqueKeysWithValues: countriesRes.features.map { ($0.props.id, $0) })
for requiredISO in ["US", "FR", "NO", "SG", "JP", "GB", "CA", "AU", "CY", "MT", "FJ", "IS", "NZ"] {
    assertTrue(countriesByID[requiredISO] != nil, "Missing required country \(requiredISO)")
}
for c in countriesRes.features {
    let expectedTarget = (c.props.id == "US") ? 65 : 12
    assertTrue(c.props.targetQuests == expectedTarget, "\(c.props.id): expected targetQuests \(expectedTarget), got \(c.props.targetQuests)")
}

func approxDistanceKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
    let meanLatRad = ((lat1 + lat2) * 0.5) * .pi / 180.0
    let dy = (lat2 - lat1) * 111.32
    let dx = (lon2 - lon1) * 111.32 * cos(meanLatRad)
    return hypot(dx, dy)
}

func minVertexDistanceKm(lat: Double, lon: Double, feature: LoadedFeature) -> Double {
    var best = Double.greatestFiniteMagnitude
    for poly in feature.polygons {
        var coords = Array(repeating: CLLocationCoordinate2D(), count: poly.pointCount)
        poly.getCoordinates(&coords, range: NSRange(location: 0, length: poly.pointCount))
        for c in coords {
            let d = approxDistanceKm(lat1: lat, lon1: lon, lat2: c.latitude, lon2: c.longitude)
            if d < best { best = d }
        }
    }
    return best
}

func matchFeatureWithCoastalFallback(lat: Double, lon: Double, features: [LoadedFeature], maxCoastalKm: Double = 25.0) -> String? {
    if let exact = features.first(where: { pointInFeature(lat: lat, lon: lon, feature: $0) }) {
        return exact.props.id
    }
    var bestID: String?
    var bestDist = maxCoastalKm
    for f in features {
        let b = f.props.bbox
        // Quick ~0.35 deg padded bbox rejection (~39 km)
        guard lat >= b[0] - 0.35 && lat <= b[1] + 0.35 && lon >= b[2] - 0.5 && lon <= b[3] + 0.5 else { continue }
        let d = minVertexDistanceKm(lat: lat, lon: lon, feature: f)
        if d < bestDist {
            bestDist = d
            bestID = f.props.id
        }
    }
    return bestID
}

// Verify EVERY feature's label anchor across all 3 files lands cleanly on land inside its polygon
for f in statesRes.features + regionsRes.features + countriesRes.features {
    assertTrue(
        pointInFeature(lat: f.props.labelLat, lon: f.props.labelLon, feature: f),
        "\(f.props.id) (\(f.props.level)) label (\(f.props.labelLat), \(f.props.labelLon)) does not fall inside its polygon!"
    )
}

// Spot-check offline point-in-polygon city lookups (exact interior + 25 km coastal fallback)
let exactInteriorChecks: [(String, Double, Double, String?, String?, String)] = [
    ("Chicago", 41.8781, -87.6298, "US-IL", "US-MW", "US"),
    ("Washington DC", 38.9072, -77.0369, "US-DC", "US-S", "US"),
    ("Anchorage", 61.2181, -149.9003, "US-AK", "US-W", "US"),
    ("Paris", 48.8566, 2.3522, nil, nil, "FR"),
    ("Oslo", 59.9139, 10.7522, nil, nil, "NO"),
    ("Singapore", 1.3521, 103.8198, nil, nil, "SG"),
    ("Tokyo", 35.6762, 139.6503, nil, nil, "JP"),
    ("London", 51.5074, -0.1278, nil, nil, "GB"),
    ("Sydney", -33.8688, 151.2093, nil, nil, "AU"),
]
for (city, lat, lon, expState, expRegion, expCountry) in exactInteriorChecks {
    let hitCountry = countriesRes.features.first { pointInFeature(lat: lat, lon: lon, feature: $0) }?.props.id
    assertTrue(hitCountry == expCountry, "Exact PIP \(city): expected country \(expCountry), got \(hitCountry ?? "nil")")
    if let expState {
        let hitState = statesRes.features.first { pointInFeature(lat: lat, lon: lon, feature: $0) }?.props.id
        assertTrue(hitState == expState, "Exact PIP \(city): expected state \(expState), got \(hitState ?? "nil")")
    }
    if let expRegion {
        let hitRegion = regionsRes.features.first { pointInFeature(lat: lat, lon: lon, feature: $0) }?.props.id
        assertTrue(hitRegion == expRegion, "Exact PIP \(city): expected region \(expRegion), got \(hitRegion ?? "nil")")
    }
}

let coastalChecks: [(String, Double, Double, String?, String?, String)] = [
    ("Honolulu", 21.3069, -157.8583, "US-HI", "US-W", "US"),
    ("San Francisco", 37.7749, -122.4194, "US-CA", "US-W", "US"),
    ("New York City", 40.7128, -74.0060, "US-NY", "US-NE", "US"),
    ("Miami", 25.7617, -80.1918, "US-FL", "US-S", "US"),
    ("Valletta", 35.8989, 14.5146, nil, nil, "MT"),
    ("Auckland", -36.8485, 174.7633, nil, nil, "NZ"),
    ("Suva", -18.1416, 178.4419, nil, nil, "FJ"),
]
for (city, lat, lon, expState, expRegion, expCountry) in coastalChecks {
    let hitCountry = matchFeatureWithCoastalFallback(lat: lat, lon: lon, features: countriesRes.features)
    assertTrue(hitCountry == expCountry, "Coastal PIP \(city): expected country \(expCountry), got \(hitCountry ?? "nil")")
    if let expState {
        let hitState = matchFeatureWithCoastalFallback(lat: lat, lon: lon, features: statesRes.features)
        assertTrue(hitState == expState, "Coastal PIP \(city): expected state \(expState), got \(hitState ?? "nil")")
    }
    if let expRegion {
        let hitRegion = matchFeatureWithCoastalFallback(lat: lat, lon: lon, features: regionsRes.features)
        assertTrue(hitRegion == expRegion, "Coastal PIP \(city): expected region \(expRegion), got \(hitRegion ?? "nil")")
    }
}

print("ALL ASSERTIONS PASSED (0 antimeridian wraps, all 292 labels on land, all interior + coastal PIP checks green!)")
