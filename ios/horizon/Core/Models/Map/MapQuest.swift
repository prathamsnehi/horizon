import CoreGraphics
import CoreLocation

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
