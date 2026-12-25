//
//  WorldAtlas.swift
//  horizon
//
//  Lazy background loader for our 3 split LZFSE-compressed standard GeoJSON
//  files (us_states, us_regions, world_countries) via Apple's built-in
//  MKGeoJSONDecoder, plus a < 1 ms pure-Swift offline point-in-polygon engine
//  with a 22 km coastal nearest-boundary fallback for piers/waterfronts.
//

import Compression
import CoreLocation
import Foundation
import MapKit

nonisolated struct WorldRegionProperties: Decodable, Sendable {
    let id: String
    let level: RegionLevel
    let name: String
    let parentID: String?
    let labelLat: Double
    let labelLon: Double
    let spanMeters: Double
    let bbox: [Double] // [minLat, maxLat, minLon, maxLon]
    let targetQuests: Double
}

nonisolated struct WorldRegionFeature: Identifiable, @unchecked Sendable {
    let properties: WorldRegionProperties
    let polygons: [MKPolygon]
    let multiPolygon: MKMultiPolygon

    var id: String { properties.id }
    var level: RegionLevel { properties.level }
    var name: String { properties.name }
    var labelCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: properties.labelLat, longitude: properties.labelLon)
    }
}

struct OfflineGeoTags: Equatable, Sendable {
    let countryCode: String?
    let macroRegionCode: String?
    let admin1Code: String?
}

@MainActor
final class WorldAtlas {
    static let shared = WorldAtlas()

    private(set) var usStates: [WorldRegionFeature] = []
    private(set) var usRegions: [WorldRegionFeature] = []
    private(set) var worldCountries: [WorldRegionFeature] = []

    private var usLoaded = false
    private var worldLoaded = false
    private var usLoadTask: Task<Void, Never>?
    private var worldLoadTask: Task<Void, Never>?

    /// Lazily decodes US States + 4 US Census Regions off the main thread.
    func ensureUSLoaded() async {
        if usLoaded { return }
        if let existing = usLoadTask {
            await existing.value
            return
        }
        let task = Task<Void, Never> {
            let (states, regions) = await Task.detached(priority: .userInitiated) {
                let s = Self.loadFeatures(named: "us_states")
                let r = Self.loadFeatures(named: "us_regions")
                return (s, r)
            }.value
            self.usStates = states
            self.usRegions = regions
            self.usLoaded = true
            self.usLoadTask = nil
        }
        usLoadTask = task
        await task.value
    }

    /// Lazily decodes World Countries off the main thread (Globe zoom or non-US lookup).
    func ensureWorldLoaded() async {
        if worldLoaded { return }
        if let existing = worldLoadTask {
            await existing.value
            return
        }
        let task = Task<Void, Never> {
            let countries = await Task.detached(priority: .userInitiated) {
                Self.loadFeatures(named: "world_countries")
            }.value
            self.worldCountries = countries
            self.worldLoaded = true
            self.worldLoadTask = nil
        }
        worldLoadTask = task
        await task.value
    }

    func ensureAllLoaded() async {
        async let us: Void = ensureUSLoaded()
        async let world: Void = ensureWorldLoaded()
        _ = await (us, world)
    }

    // MARK: Offline Point-in-Polygon + 22 km Coastal Fallback (< 1 ms)

    func tagOffline(coordinate: CLLocationCoordinate2D) async -> OfflineGeoTags {
        await ensureUSLoaded()

        let lon = max(-179.9998, min(179.9998, coordinate.longitude))
        let lat = max(-85.0, min(85.0, coordinate.latitude))
        let coord = CLLocationCoordinate2D(latitude: lat, longitude: lon)

        // 1. Fast US States check (covers contiguous US, AK, HI, DC)
        if let stateHit = Self.findRegion(containing: coord, in: usStates, coastalFallbackKm: 22.0) {
            let macro = USRegions.censusRegion(for: stateHit.id)
            return OfflineGeoTags(countryCode: "US", macroRegionCode: macro, admin1Code: stateHit.id)
        }

        // 2. Global countries check
        await ensureWorldLoaded()
        if let countryHit = Self.findRegion(containing: coord, in: worldCountries, coastalFallbackKm: 22.0) {
            let code = countryHit.id.uppercased()
            return OfflineGeoTags(countryCode: code, macroRegionCode: nil, admin1Code: nil)
        }

        return OfflineGeoTags(countryCode: nil, macroRegionCode: nil, admin1Code: nil)
    }

    // MARK: Pure Offline LZFSE + MKGeoJSONDecoder Loader

    nonisolated private static func loadFeatures(named resource: String) -> [WorldRegionFeature] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "geojson.lzfse", subdirectory: "WorldAtlas")
                ?? Bundle.main.url(forResource: resource, withExtension: "geojson.lzfse") else {
            return []
        }
        return autoreleasepool {
            guard let compressed = try? Data(contentsOf: url),
                  let raw = try? (compressed as NSData).decompressed(using: .lzfse) as Data,
                  let objects = try? MKGeoJSONDecoder().decode(raw) else {
                return []
            }
            let decoder = JSONDecoder()
            var features: [WorldRegionFeature] = []
            features.reserveCapacity(objects.count)

            for object in objects {
                guard let feature = object as? MKGeoJSONFeature,
                      let propData = feature.properties,
                      let props = try? decoder.decode(WorldRegionProperties.self, from: propData) else {
                    continue
                }
                var polygons: [MKPolygon] = []
                for geom in feature.geometry {
                    if let poly = geom as? MKPolygon {
                        polygons.append(poly)
                    } else if let multi = geom as? MKMultiPolygon {
                        polygons.append(contentsOf: multi.polygons)
                    }
                }
                guard !polygons.isEmpty else { continue }
                let multi = MKMultiPolygon(polygons)
                multi.title = props.id
                features.append(WorldRegionFeature(properties: props, polygons: polygons, multiPolygon: multi))
            }
            return features
        }
    }

    // MARK: Pure Swift Ray-Casting & Coastal Nearest-Border Math

    nonisolated private static func findRegion(
        containing coord: CLLocationCoordinate2D,
        in features: [WorldRegionFeature],
        coastalFallbackKm: Double
    ) -> WorldRegionFeature? {
        let mapPoint = MKMapPoint(coord)

        // Exact PIP pass
        for feature in features {
            guard bboxContains(feature.properties.bbox, lat: coord.latitude, lon: coord.longitude, marginDeg: 0) else {
                continue
            }
            for poly in feature.polygons {
                guard poly.boundingMapRect.contains(mapPoint) else { continue }
                if polygonContains(poly, point: mapPoint) {
                    return feature
                }
            }
        }

        // Coastal / pier nearest-border fallback (Navy Pier, Santa Monica Pier, Key West, Waikiki)
        let marginDeg = coastalFallbackKm / 111.0 + 0.05
        var bestFeature: WorldRegionFeature?
        var bestDistMeters = coastalFallbackKm * 1000.0
        let cosLat = max(0.15, cos(coord.latitude * .pi / 180))

        for feature in features {
            guard bboxContains(feature.properties.bbox, lat: coord.latitude, lon: coord.longitude, marginDeg: marginDeg) else {
                continue
            }
            for poly in feature.polygons {
                let d = minDistanceToRingMeters(coord: coord, cosLat: cosLat, polygon: poly)
                if d < bestDistMeters {
                    bestDistMeters = d
                    bestFeature = feature
                }
            }
        }
        return bestFeature
    }

    nonisolated private static func bboxContains(_ bbox: [Double], lat: Double, lon: Double, marginDeg: Double) -> Bool {
        guard bbox.count == 4 else { return true }
        return lat >= bbox[0] - marginDeg && lat <= bbox[1] + marginDeg
            && lon >= bbox[2] - marginDeg && lon <= bbox[3] + marginDeg
    }

    nonisolated private static func polygonContains(_ polygon: MKPolygon, point: MKMapPoint) -> Bool {
        guard ringContains(points: polygon.points(), count: polygon.pointCount, point: point) else {
            return false
        }
        if let holes = polygon.interiorPolygons {
            for hole in holes where hole.boundingMapRect.contains(point) {
                if ringContains(points: hole.points(), count: hole.pointCount, point: point) {
                    return false
                }
            }
        }
        return true
    }

    nonisolated private static func ringContains(points: UnsafePointer<MKMapPoint>, count: Int, point: MKMapPoint) -> Bool {
        guard count >= 3 else { return false }
        var inside = false
        var j = count - 1
        for i in 0..<count {
            let pi = points[i]
            let pj = points[j]
            if ((pi.y > point.y) != (pj.y > point.y)) {
                let denom = pj.y - pi.y
                if denom != 0 {
                    let xIntersect = (pj.x - pi.x) * (point.y - pi.y) / denom + pi.x
                    if point.x < xIntersect {
                        inside.toggle()
                    }
                }
            }
            j = i
        }
        return inside
    }

    nonisolated private static func minDistanceToRingMeters(
        coord: CLLocationCoordinate2D,
        cosLat: Double,
        polygon: MKPolygon
    ) -> Double {
        let count = polygon.pointCount
        guard count >= 2 else { return .infinity }
        let pts = polygon.points()
        var best = Double.infinity
        let metersPerLat = 111_320.0
        let metersPerLon = 111_320.0 * cosLat

        for i in 0..<count {
            let a = pts[i].coordinate
            let b = pts[(i + 1) % count].coordinate
            let ax = (a.longitude - coord.longitude) * metersPerLon
            let ay = (a.latitude - coord.latitude) * metersPerLat
            let bx = (b.longitude - coord.longitude) * metersPerLon
            let by = (b.latitude - coord.latitude) * metersPerLat
            let dx = bx - ax
            let dy = by - ay
            let lenSq = dx * dx + dy * dy
            let t = lenSq > 0 ? max(0, min(1, -(ax * dx + ay * dy) / lenSq)) : 0
            let px = ax + t * dx
            let py = ay + t * dy
            let d = hypot(px, py)
            if d < best { best = d }
        }
        return best
    }
}
