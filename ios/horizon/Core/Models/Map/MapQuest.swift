import CoreGraphics
import CoreLocation
import Foundation

struct MapQuest: Identifiable, Hashable {
    enum ID: Int {
        case theatre, daley, cultural, goodman
        case bean, crown, pavilion, lurie
        case stateBridge, memorial, duSable, wrigley
        case sullivan, federal, rookery, willis
        case lions, southGarden, fountain, agora
        case marina, blues, murdoch, mart
        case merlion, gallery, civilisations, cavenagh, victoria, anderson
        case rossio, figueira, carmo, station, arch, comercio
        case pagoda, kodai, sannen, yasaka, ninen, kiyomizu
        case garden, museum, cathedral, greenmarket, nationalGallery, cityHall
        case customs, cadmans, contemporary, government, opera, cenotaph
    }

    enum District: String {
        case loop = "The Loop", millennium = "Millennium Park", river = "Riverwalk"
        case architecture = "Architecture", grant = "Grant Park", north = "River North"
        case civic = "Civic District", bay = "Marina Bay"
        case baixa = "Baixa", chiado = "Chiado", higashiyama = "Higashiyama"
        case gardens = "Company’s Garden", cityBowl = "City Bowl"
        case quay = "Circular Quay", rocks = "The Rocks", martin = "Martin Place"
    }

    let id: ID
    let district: District
    let title: String
    let place: String
    let clue: String
    let coordinate: CLLocationCoordinate2D
    private let radius: CGFloat

    func pocket(in atlas: MapAtlas) -> MapPocket {
        MapPocket(center: atlas.local(coordinate), radius: radius, seed: CGFloat(id.rawValue) * 1.37)
    }

    func distanceMiles(in city: MapCity) -> Double {
        let from = CLLocation(latitude: city.atlas.origin.latitude, longitude: city.atlas.origin.longitude)
        let to = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return from.distance(from: to) / 1_609.344
    }

    func walkingMinutes(in city: MapCity) -> Int {
        max(3, Int((distanceMiles(in: city) * 20).rounded()))
    }

    func difficulty(in city: MapCity) -> DifficultyRating {
        let miles = distanceMiles(in: city)
        if miles < 0.35 { return .easy }
        if miles < 0.75 { return .moderate }
        return .hard
    }

    func estimatedActivityMinutes(in city: MapCity) -> Int {
        20 + (id.rawValue % 3) * 10
    }

    func categories(in city: MapCity) -> [String] {
        [district.rawValue, city.name]
    }

    func locationInformation(in city: MapCity) -> LocationInformation {
        let query = "\(place), \(city.name)"
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? place
        let mapsURL = "https://maps.apple.com/?ll=\(coordinate.latitude),\(coordinate.longitude)&q=\(query)"
        return LocationInformation(
            name: place,
            address: "\(district.rawValue), \(city.name)",
            locationDescription: clue,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            googleMapsURL: mapsURL,
            distanceMiles: distanceMiles(in: city),
            transportationOptions: [
                TransportationOption(
                    mode: .walking,
                    estimatedTravelMinutes: walkingMinutes(in: city),
                    isRecommended: true
                )
            ]
        )
    }

    func makeQuest(in city: MapCity) -> Quest {
        Quest(
            title: title,
            questDescription: clue,
            difficulty: difficulty(in: city),
            estimatedActivityMinutes: estimatedActivityMinutes(in: city),
            categories: categories(in: city),
            origin: .personalized,
            locationInformation: locationInformation(in: city),
            mapQuestID: id.rawValue
        )
    }

    static func == (lhs: MapQuest, rhs: MapQuest) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    init(_ id: ID, _ district: District, _ title: String, _ place: String, _ clue: String,
         _ latitude: Double, _ longitude: Double, radius: CGFloat = 97) {
        self.id = id
        self.district = district
        self.title = title
        self.place = place
        self.clue = clue
        coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        self.radius = radius
    }
}
