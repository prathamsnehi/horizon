import CoreLocation

struct MapCity: Identifiable {
    let name: String
    let country: String
    let atlas: MapAtlas
    let countryCenter: CLLocationCoordinate2D
    let countryDistance: Double
    let quests: [MapQuest]
    var id: String { name }

    static let chicago = MapCity(
        name: "Chicago", country: "United States", atlas: MapAtlas(41.88322, -87.62785),
        countryCenter: .init(latitude: 38.5, longitude: -97.5), countryDistance: 19_800_000,
        quests: MapQuest.chicago
    )

    // Order the other presets from the smallest country to the largest.
    static let all: [MapCity] = [
        chicago,
        MapCity(name: "Singapore", country: "Singapore", atlas: MapAtlas(1.28837, 103.85259),
                countryCenter: .init(latitude: 1.35, longitude: 103.82), countryDistance: 202_000,
                quests: MapQuest.singapore),
        MapCity(name: "Lisbon", country: "Portugal", atlas: MapAtlas(38.71258, -9.13835),
                countryCenter: .init(latitude: 39.6, longitude: -8), countryDistance: 1_550_000,
                quests: MapQuest.lisbon),
        MapCity(name: "Kyoto", country: "Japan", atlas: MapAtlas(34.99885, 135.78096),
                countryCenter: .init(latitude: 36.2, longitude: 137), countryDistance: 7_500_000,
                quests: MapQuest.kyoto),
        MapCity(name: "Cape Town", country: "South Africa", atlas: MapAtlas(-33.9271, 18.41582),
                countryCenter: .init(latitude: -29, longitude: 24), countryDistance: 6_950_000,
                quests: MapQuest.capeTown),
        MapCity(name: "Sydney", country: "Australia", atlas: MapAtlas(-33.86087, 151.2099),
                countryCenter: .init(latitude: -26, longitude: 134), countryDistance: 15_200_000,
                quests: MapQuest.sydney)
    ]

    static func find(mapQuestID: Int) -> (city: MapCity, quest: MapQuest)? {
        for city in all {
            if let quest = city.quests.first(where: { $0.id.rawValue == mapQuestID }) {
                return (city, quest)
            }
        }
        return nil
    }
}
