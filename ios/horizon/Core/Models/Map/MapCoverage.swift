import CoreGraphics
import CoreLocation

final class MapCoverage {
    typealias Ring = [CLLocationCoordinate2D]

    let path: CGPath
    let polygons: [[Ring]]

    init(path: CGPath) {
        self.path = path
        // Each disconnected discovery has its own exterior and any holes inside it.
        polygons = path.componentsSeparated(using: .evenOdd).map { Self.rings(of: $0) }
    }

    private static func rings(of component: CGPath) -> [Ring] {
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
        let ordered = loops.filter { $0.count > 2 }.map { (points: $0, area: signedArea($0)) }
            .sorted { abs($0.area) > abs($1.area) }
        return ordered.enumerated().map { index, loop in
            var ring = loop.points.map { MapAtlas.coordinate($0) }
            // Local y points south. GeoJSON exterior rings run counterclockwise.
            if (loop.area > 0) == (index == 0) { ring.reverse() }
            ring.append(ring[0])
            return ring
        }
    }
}
