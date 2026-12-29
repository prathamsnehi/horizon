import MapKit

/// Only the country code leaves the device. Completed visits never enter a request.
actor CityAtlasService {
    static let shared = CityAtlasService()
    private var centers = [Entry]()
    private var metros = [CityArea]()

    nonisolated private struct Entry: Decodable, Sendable {
        let id: String
        let name: String
        let point: CLLocationCoordinate2D
        let size: Double
        let payload: String

        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            id = try row.decode(String.self)
            name = try row.decode(String.self)
            point = try CLLocationCoordinate2D(latitude: row.decode(Double.self), longitude: row.decode(Double.self))
            size = try row.decode(Double.self)
            payload = try row.decode(String.self)
        }

        var town: CityArea {
            let km = min(26, max(3, sqrt(size / 3500 / .pi)))
            return CityArea(id: "geo-" + id, name: name, center: point, areaKm2: .pi * km * km,
                            polygons: [], population: Int(size))
        }

        func censusArea() -> CityArea? {
            guard let rings = try? JSONDecoder().decode([[[[Double]]]].self, from: Data(payload.utf8)) else { return nil }
            let polygons = rings.compactMap { group -> MKPolygon? in
                func polygon(_ ring: [[Double]], holes: [MKPolygon] = []) -> MKPolygon {
                    let points = ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
                    return MKPolygon(coordinates: points, count: points.count, interiorPolygons: holes)
                }
                guard let first = group.first else { return nil }
                return polygon(first, holes: group.dropFirst().map { polygon($0) })
            }
            guard !polygons.isEmpty else { return nil }
            return CityArea(id: "us-" + id, name: name, center: point, areaKm2: max(0.1, size),
                            polygons: polygons, population: 0)
        }
    }

    private func load(_ name: String) -> [Entry] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "cities")
                ?? Bundle.main.url(forResource: name, withExtension: "cities", subdirectory: "WorldAtlas"),
              let bytes = try? NSData(contentsOf: url)?.decompressed(using: .lzfse) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: bytes as Data)) ?? []
    }

    // Map and Explore share the last resolved destination, including its boundary polygons.
    private var lastDestination: (point: CLLocationCoordinate2D, atlas: CityAtlas)?

    func destination(at point: CLLocationCoordinate2D, name: String) async -> CityAtlas {
        if let lastDestination,
           lastDestination.point.latitude == point.latitude,
           lastDestination.point.longitude == point.longitude {
            return lastDestination.atlas
        }
        let country = await WorldAtlas.shared.tagOffline(coordinate: point).countryCode
        let atlas = await resolve(point, name: name, country: country)
        if !Task.isCancelled { lastDestination = (point, atlas) }
        return atlas
    }

    func resolve(_ point: CLLocationCoordinate2D, name: String, country: String?) async -> CityAtlas {
        if centers.isEmpty { centers = load("CityCenters") }
        let origin = MKMapPoint(point)
        let nearby = centers.filter {
            abs($0.point.latitude - point.latitude) < 2 && origin.distance(to: MKMapPoint($0.point)) < 160_000
        }
        let towns = nearby.map(\.town).sorted { $0.distance(to: point) < $1.distance(to: point) }
        let nearest = nearby.min { origin.distance(to: MKMapPoint($0.point)) < origin.distance(to: MKMapPoint($1.point)) }
        var areas = [CityArea]()
        var source = "GeoNames · CC BY 4.0"
        var actualMetro: CityArea?
        if country == "US" || (country == nil && nearest?.payload == "USA") {
            if metros.isEmpty { metros = load("MetroUS").compactMap { $0.censusArea() } }
            actualMetro = metros.first { $0.contains(point) }
            let bin = Int(floor(point.longitude / 10))
            for key in (bin-1)...(bin+1) where abs(Double(key)*10 + 5 - point.longitude) < 8 {
                let rows = load("PlacesUS\(key)")
                for row in rows where abs(row.point.latitude - point.latitude) < 5 {
                    if origin.distance(to: MKMapPoint(row.point)) < 140_000 || actualMetro?.contains(row.point) == true {
                        if let area = row.censusArea() { areas.append(area) }
                    }
                }
            }
            source += " · U.S. Census Bureau 2024"
        } else if let code = nearest?.payload, let result = try? await boundaries(code, near: point) {
            areas = result.0
            source += " · " + result.1
        }

        let matching = areas.first { $0.contains(point) }
        let fallback = CityArea(id: "local-\(point.latitude)-\(point.longitude)", name: name,
                                center: point, areaKm2: 80, polygons: [], population: 0)
        let city = matching ?? towns.first(where: { $0.contains(point) }) ?? fallback
        // Outside a statistical area, anchor a shared catchment to a nearby population center.
        let hub = towns.filter { $0.distance(to: city.center) < 45_000 }.max { $0.population < $1.population } ?? city
        let radius = max(55.0, min(90, sqrt(Double(hub.population)) / 15))
        var metro = actualMetro ?? CityArea(id: "hub-" + hub.id, name: hub.name, center: hub.center,
                                             areaKm2: .pi * radius * radius, polygons: [], population: hub.population)
        var neighbors = areas.filter { $0.id != city.id && metro.contains($0.center) }
        if areas.isEmpty || matching == nil || neighbors.isEmpty {
            for town in towns where metro.contains(town.center) && town.name != city.name {
                if !city.contains(town.center) && !neighbors.contains(where: { $0.contains(town.center) }) {
                    neighbors.append(town)
                }
            }
        }
        if neighbors.isEmpty, let next = towns.first(where: { $0.name != city.name && !city.contains($0.center) }) {
            let km = city.distance(to: next.center)/1000 + 10
            metro = CityArea(id: "near-" + city.id, name: city.name, center: city.center,
                             areaKm2: .pi * km * km, polygons: [], population: 0)
            neighbors = [next]
        }
        neighbors.sort { $0.distance(to: city.center) < $1.distance(to: city.center) }
        let core = towns.filter { metro.contains($0.center) }.max { $0.population < $1.population }
        return CityAtlas(city: city, metro: metro, neighbors: neighbors, source: source, metroCore: core?.center)
    }

    nonisolated private struct BoundarySet: Decodable {
        let boundaryCanonical: String?
        let boundaryType: String
        let boundarySource: String
        let boundaryLicense: String
        let simplifiedGeometryGeoJSON: URL
        let admUnitCount: String
    }

    private func download(_ url: URL, key: String) async throws -> Data {
        guard url.scheme == "https", url.host == "www.geoboundaries.org" else { throw URLError(.badURL) }
        let cache = URL.cachesDirectory.appending(path: "CityAtlas", directoryHint: .isDirectory)
        let file = cache.appending(path: key)
        let saved = try? Data(contentsOf: file, options: .mappedIfSafe)
        if let saved, let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           date.timeIntervalSinceNow > -30 * 86400 { return saved }
        do {
            let (temp, response) = try await URLSession.shared.download(for: URLRequest(url: url, timeoutInterval: 15))
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let length = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize, length < 24_000_000
            else { throw URLError(.badServerResponse) }
            let data = try Data(contentsOf: temp)
            guard data.first == 91 || data.first == 123 else { throw URLError(.cannotParseResponse) }
            try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
            return data
        } catch {
            if let saved { return saved }
            throw error
        }
    }

    private static func area(of polygon: MKPolygon) -> Double {
        let points = polygon.points()
        var twiceArea = 0.0
        for i in 0..<polygon.pointCount {
            let a = points[i], b = points[(i + 1) % polygon.pointCount]
            twiceArea += a.x * b.y - b.x * a.y
        }
        return abs(twiceArea) / 2 - (polygon.interiorPolygons ?? []).reduce(0) { $0 + area(of: $1) }
    }

    private func boundaries(_ code: String, near point: CLLocationCoordinate2D) async throws -> ([CityArea], String)? {
        let index = URL(string: "https://www.geoboundaries.org/api/current/gbOpen/\(code)/ALL/")!
        let metadata = try await download(index, key: code)
        let levels = try JSONDecoder().decode([BoundarySet].self, from: metadata)
            .filter { $0.boundaryType != "ADM0" && (Int($0.admUnitCount) ?? 0) < 8000 }
        let level = levels.last(where: {
            let label = $0.boundaryCanonical?.lowercased() ?? ""
            return ["municip", "city", "commune", "local government"].contains { label.contains($0) }
        }) ?? levels.last
        guard let level else { return nil }
        let bytes = try await download(level.simplifiedGeometryGeoJSON, key: code + level.boundaryType)
        try Task.checkCancellation()
        let features = try MKGeoJSONDecoder().decode(bytes).compactMap { $0 as? MKGeoJSONFeature }
        let origin = MKMapPoint(point)
        var areas = [CityArea]()
        for feature in features {
            let polygons = feature.geometry.flatMap { shape -> [MKPolygon] in
                if let polygon = shape as? MKPolygon { return [polygon] }
                return (shape as? MKMultiPolygon)?.polygons ?? []
            }
            guard let main = polygons.max(by: { $0.boundingMapRect.width < $1.boundingMapRect.width }),
                  let data = feature.properties,
                  let props = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let name = props["shapeName"] as? String, let id = props["shapeID"] as? String else { continue }
            let meters = MKMetersPerMapPointAtLatitude(main.coordinate.latitude)
            let km2 = polygons.reduce(0.0) { sum, polygon in
                sum + Self.area(of: polygon) * meters * meters / 1e6
            }
            guard km2 > 0, km2 < 12000, origin.distance(to: MKMapPoint(main.coordinate)) < 120_000 else { continue }
            areas.append(CityArea(id: "gb-" + id, name: name, center: main.coordinate, areaKm2: km2,
                                  polygons: polygons, population: 0))
        }
        return (areas, "geoBoundaries · \(level.boundarySource) · \(level.boundaryLicense)")
    }
}
