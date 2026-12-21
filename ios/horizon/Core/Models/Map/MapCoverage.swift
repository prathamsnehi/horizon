import CoreGraphics
import CoreLocation
import Foundation

// Every walk joins its destination to the existing footprint. The largest
// ring encloses the connected area. Smaller rings are still-fogged blocks.
final class MapCoverage {
    let path: CGPath
    let rings: [[CLLocationCoordinate2D]]

    init(path: CGPath) {
        self.path = path
        var loops: [[CGPoint]] = []
        path.applyWithBlock { element in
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
        rings = ordered.enumerated().map { index, loop in
            // Long street edges can cross the entire viewport while both
            // endpoints are offscreen. Keep intermediate samples for projection.
            var samples: [CLLocationCoordinate2D] = []
            var previous = loop.points.last!
            for point in loop.points {
                let dx = point.x - previous.x, dy = point.y - previous.y
                let count = max(1, Int(ceil(hypot(dx, dy) / 20)))
                for i in 1...count {
                    let t = CGFloat(i) / CGFloat(count)
                    samples.append(MapAtlas.coordinate(CGPoint(x: previous.x + dx * t, y: previous.y + dy * t)))
                }
                previous = point
            }
            // Local y points south. GeoJSON exterior rings run counterclockwise.
            if (loop.area > 0) == (index == 0) { samples.reverse() }
            return samples
        }
    }
}
