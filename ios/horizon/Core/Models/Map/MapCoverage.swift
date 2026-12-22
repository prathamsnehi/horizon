import CoreGraphics
import MapKit

final class MapCoverage {
    let path: CGPath
    private let atlas: MapAtlas
    // Build the distant highlight only when the camera first leaves street level.
    private(set) lazy var overlay = MKMultiPolygon(
        path.componentsSeparated(using: .evenOdd).compactMap { polygon(for: $0) }
    )

    init(path: CGPath, atlas: MapAtlas) {
        self.atlas = atlas
        self.path = path
    }

    private func polygon(for component: CGPath) -> MKPolygon? {
        var loops: [[CGPoint]] = []
        component.applyWithBlock { element in
            let item = element.pointee
            switch item.type {
            case .moveToPoint: loops.append([item.points[0]])
            case .addLineToPoint: loops[loops.count - 1].append(item.points[0])
            default: break
            }
        }
        func signedArea(_ loop: [CGPoint]) -> CGFloat {
            var sum: CGFloat = 0
            var previous = loop.last!
            for point in loop {
                sum += previous.x * point.y - point.x * previous.y
                previous = point
            }
            return sum
        }
        // Within each connected component the largest ring encloses all holes.
        let rings = loops.filter { $0.count > 2 }
            .sorted { abs(signedArea($0)) > abs(signedArea($1)) }
            .map { $0.map { atlas.coordinate($0) } }
        guard let exterior = rings.first else { return nil }
        let holes = rings.dropFirst().map { MKPolygon(coordinates: $0, count: $0.count) }
        return MKPolygon(coordinates: exterior, count: exterior.count, interiorPolygons: holes)
    }
}
