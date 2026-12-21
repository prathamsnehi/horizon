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
    }

    enum District: String {
        case loop = "The Loop", millennium = "Millennium Park", river = "Riverwalk"
        case architecture = "Architecture", grant = "Grant Park", north = "River North"
    }

    let id: ID
    let district: District
    let title: String
    let place: String
    let clue: String
    let coordinate: CLLocationCoordinate2D
    let pocket: MapPocket
    private let requires: ID?
    private let approach: [CGPoint]

    static func == (lhs: MapQuest, rhs: MapQuest) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    init(_ id: ID, _ district: District, _ title: String, _ place: String, _ clue: String,
         _ latitude: Double, _ longitude: Double, via streets: [CGPoint],
         after: ID? = nil, radius: CGFloat = 97) {
        self.id = id
        self.district = district
        self.title = title
        self.place = place
        self.clue = clue
        coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let center = MapAtlas.local(coordinate)
        pocket = MapPocket(center: center, radius: radius, seed: CGFloat(id.rawValue) * 1.37)
        requires = after
        approach = [.zero] + streets + [center]
    }

    var prerequisite: MapQuest? {
        requires.flatMap { key in Self.catalog.first { $0.id == key } }
    }

    func available(in completed: Set<MapQuest>) -> Bool {
        !completed.contains(self) && (prerequisite.map { completed.contains($0) } ?? true)
    }

    func route(from origin: MapQuest?) -> MapWalk {
        let start = origin?.approach ?? [.zero]
        let junction = zip(start, approach).prefix(while: { $0 == $1 }).count - 1
        return MapWalk(points: Array(start[junction...].reversed()) + approach.dropFirst(junction + 1))
    }
}
