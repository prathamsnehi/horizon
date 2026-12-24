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

    func pocket(in atlas: MapAtlas) -> DiscoveryArea {
        DiscoveryArea(center: atlas.local(coordinate), radius: radius, seed: CGFloat(id.rawValue) * 1.37)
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

extension MapCity {
    var initialOffers: [MapQuestOffer] {
        quests.prefix(3).map { MapQuestOffer($0, in: self) }
    }
}

struct MapQuestOffer {
    let quest: MapQuest
    let distanceMiles: Double
    let categories: [String]

    init(_ quest: MapQuest, in city: MapCity) {
        self.quest = quest
        categories = [quest.district.rawValue, city.name]
        let origin = city.atlas.origin
        let from = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
        let to = CLLocation(latitude: quest.coordinate.latitude, longitude: quest.coordinate.longitude)
        distanceMiles = from.distance(from: to) / 1_609.344
    }

    var difficulty: DifficultyRating {
        if distanceMiles < 0.35 { return .easy }
        if distanceMiles < 0.75 { return .moderate }
        return .hard
    }

    var estimatedActivityMinutes: Int { 20 + (quest.id.rawValue % 3) * 10 }

    func makeQuest(in city: MapCity) -> Quest {
        let coordinate = quest.coordinate
        let query = "\(quest.place), \(city.name)"
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? quest.place
        let mapsURL = "https://maps.apple.com/?ll=\(coordinate.latitude),\(coordinate.longitude)&q=\(query)"
        let minutesPerMile = 20.0
        let location = LocationInformation(
            name: quest.place,
            address: "\(quest.district.rawValue), \(city.name)",
            locationDescription: quest.clue,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            googleMapsURL: mapsURL,
            distanceMiles: distanceMiles,
            transportationOptions: [
                TransportationOption(
                    mode: .walking,
                    estimatedTravelMinutes: max(3, Int((distanceMiles * minutesPerMile).rounded())),
                    isRecommended: true
                )
            ]
        )
        return Quest(
            title: quest.title,
            questDescription: quest.clue,
            difficulty: difficulty,
            estimatedActivityMinutes: estimatedActivityMinutes,
            categories: categories,
            origin: .personalized,
            locationInformation: location,
            mapQuestID: quest.id.rawValue
        )
    }
}
