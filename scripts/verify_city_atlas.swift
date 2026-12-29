// Compile with CityProgress, CityAtlasService, RegionProgress and WorldAtlas.
// Put the executable beside copies of the *.cities files (see ios/docs/city-metro.md).
import MapKit

@main
enum VerifyCityAtlas {
    static func main() async {
        let mpls = CLLocationCoordinate2D(latitude: 44.98, longitude: -93.26)
        let stp = CLLocationCoordinate2D(latitude: 44.944, longitude: -93.093)
        let sf = CLLocationCoordinate2D(latitude: 37.775, longitude: -122.419)
        let service = CityAtlasService.shared
        let twin = await service.resolve(mpls, name: "North Loop", country: "US")
        let east = await service.resolve(stp, name: "Downtown", country: "US")
        let west = await service.resolve(sf, name: "SoMa", country: "US")
        for area in [twin, east, west] {
            print(area.city.name, area.city.frame.distance, area.metro.name, area.neighbors.count)
            precondition(!area.city.estimated && !area.metro.estimated)
            precondition(area.metroStart > area.city.frame.distance)
            precondition((10...20).contains(area.city.target))
            precondition((20...35).contains(area.metroTarget))
        }
        precondition(twin.city.name == "Minneapolis" && west.city.name == "San Francisco")
        precondition(west.city.frame.distance < 120_000)
        precondition(twin.metro == east.metro && twin.metro != west.metro)
        precondition(twin.municipality(at: stp) == east.city)
        let suburb = CLLocationCoordinate2D(latitude: 44.953, longitude: -93.455)
        let suburban = await service.resolve(suburb, name: "Minnetonka", country: "US")
        precondition(suburban.metro == twin.metro && !suburban.city.contains(mpls))
        guard let core = suburban.metroCore else { fatalError("Missing metro core") }
        precondition(suburban.metro.contains(core) && twin.city.contains(core))
        let firstVisit = CityProgress(atlas: twin, pins: [(UUID(), stp)])
        precondition(firstVisit.exploredCities == [east.city] && firstVisit.metro.count == 1)
        var visits = (0..<twin.metroTarget).map { _ in (UUID(), mpls) }
        let one = CityProgress(atlas: twin, pins: visits)
        precondition(one.city.percentage == 100 && one.metro.percentage < 100)
        precondition(one.exploredCities == [twin.city])
        visits[0] = (UUID(), stp)
        let both = CityProgress(atlas: twin, pins: visits)
        precondition(both.metro.percentage == 100 && both.counts.count == 2)
        precondition(Set(both.exploredCities) == [twin.city, east.city])
        precondition(CityProgress(atlas: east, pins: visits).city.count == 1)
        let unvisited = CityProgress(atlas: west, pins: visits)
        precondition(unvisited.metro.percentage == 0 && unvisited.exploredCities.isEmpty)
        if CommandLine.arguments.contains("--network") {
            let point = CLLocationCoordinate2D(latitude: 52.372, longitude: 4.893)
            let atlas = await service.resolve(point, name: "Amsterdam", country: "NL")
            print(atlas.city.name, atlas.city.estimated, atlas.source)
            precondition(!atlas.city.estimated && atlas.city.name == "Amsterdam" && atlas.city.contains(point) && !atlas.neighbors.isEmpty)
        }
        print("City and metro checks passed")
    }
}
