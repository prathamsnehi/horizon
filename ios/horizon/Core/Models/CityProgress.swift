import MapKit

/// Immutable geographic scope shared by the map, progress sheet and discovery actor.
nonisolated struct CityArea: Identifiable, Hashable, @unchecked Sendable {
    let id: String
    let name: String
    let center: CLLocationCoordinate2D
    let areaKm2: Double
    let polygons: [MKPolygon]
    let population: Int
    var estimated: Bool { polygons.isEmpty }
    var radius: Double { sqrt(areaKm2 / .pi) * 1000 }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    func contains(_ coordinate: CLLocationCoordinate2D) -> Bool {
        if estimated { return distance(to: coordinate) <= radius }
        let point = MKMapPoint(coordinate)
        return polygons.contains {
            $0.boundingMapRect.contains(point) && WorldAtlas.polygonContains($0, point: point)
        }
    }

    func distance(to coordinate: CLLocationCoordinate2D) -> Double {
        MKMapPoint(center).distance(to: MKMapPoint(coordinate))
    }

    var bounds: MKMapRect {
        if estimated {
            let r = radius * MKMapPointsPerMeterAtLatitude(center.latitude)
            let p = MKMapPoint(center)
            return MKMapRect(x: p.x-r, y: p.y-r, width: 2*r, height: 2*r)
        }
        // Keep offshore islands in scoring, but don't let them dominate a portrait camera.
        let near = polygons.filter { distance(to: $0.coordinate) <= max(12_000, 2 * radius) }
        return (near.isEmpty ? polygons : near).reduce(MKMapRect.null) { $0.union($1.boundingMapRect) }
    }

    var frame: (center: CLLocationCoordinate2D, distance: Double) {
        let rect = bounds
        let midpoint = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
        let meters = MKMetersPerMapPointAtLatitude(midpoint.latitude)
        let distance = max(rect.width * 4.8, rect.height * 2.9) * meters
        return (midpoint, min(320_000, max(18_000, distance)))
    }

    var discoveryRadius: Double {
        let rect = bounds
        let scale = MKMetersPerMapPointAtLatitude(center.latitude)
        let point = MKMapPoint(center)
        let span = max(point.x - rect.minX, rect.maxX - point.x, point.y - rect.minY, rect.maxY - point.y)
        return max(1500, span * scale)
    }

    var target: Int { areaKm2 < 50 ? 10 : areaKm2 < 250 ? 15 : 20 }
}

nonisolated struct CityAtlas: Sendable {
    let city: CityArea
    let metro: CityArea
    let neighbors: [CityArea]
    let source: String
    var metroCore: CLLocationCoordinate2D? = nil

    var metroStart: Double { neighbors.isEmpty ? 650_000 : city.frame.distance * 1.35 }
    var metroName: String {
        if metro.id == "us-33460" { return "Twin Cities" }
        if metro.id == "us-41860" { return "Bay Area" }
        return (metro.id.hasPrefix("us-") ? String(metro.name.prefix(while: { $0 != "-" })) : metro.name) + " Metro"
    }

    var metroTarget: Int { metro.areaKm2 < 1500 ? 20 : metro.areaKm2 < 6000 ? 25 : metro.areaKm2 < 15000 ? 30 : 35 }
    func municipality(at point: CLLocationCoordinate2D) -> CityArea? {
        if !city.estimated && city.contains(point) { return city }
        if let match = neighbors.first(where: { !$0.estimated && $0.contains(point) }) { return match }
        return ([city] + neighbors).filter { $0.estimated && $0.contains(point) }
            .min { $0.distance(to: point) < $1.distance(to: point) }
    }
}

nonisolated struct CityScore: Equatable, Sendable {
    let count: Int
    let target: Int
    let cities: Int
    let requiredCities: Int
    var percentage: Int {
        let visits = min(1, Double(count) / Double(target))
        guard requiredCities > 0 else { return min(100, count * 100 / target) }
        let breadth = min(1, Double(cities) / Double(requiredCities))
        return Int((80 * visits + 20 * breadth).rounded(.down))
    }
}

nonisolated struct CityProgress {
    let atlas: CityAtlas
    let cityIDs: Set<UUID>
    let metroIDs: Set<UUID>
    let counts: [String: Int]
    let exploredCities: [CityArea]
    var city: CityScore {
        CityScore(count: cityIDs.count, target: atlas.city.target, cities: 0, requiredCities: 0)
    }
    var metro: CityScore {
        CityScore(count: metroIDs.count, target: atlas.metroTarget, cities: counts.count, requiredCities: 2)
    }

    init(atlas: CityAtlas, pins: [(id: UUID, coordinate: CLLocationCoordinate2D)]) {
        self.atlas = atlas
        var local = Set<UUID>(), regional = Set<UUID>()
        var visits = [String: Int]()
        for pin in pins where atlas.metro.contains(pin.coordinate) || atlas.city.contains(pin.coordinate) {
            let place = atlas.municipality(at: pin.coordinate)
            if place == atlas.city { local.insert(pin.id) }
            if atlas.metro.contains(pin.coordinate), regional.insert(pin.id).inserted, let place {
                visits[place.id, default: 0] += 1
            }
        }
        cityIDs = local
        metroIDs = regional
        counts = visits
        exploredCities = (local.isEmpty ? [] : [atlas.city]) + atlas.neighbors.filter { visits[$0.id] != nil }
    }
}
