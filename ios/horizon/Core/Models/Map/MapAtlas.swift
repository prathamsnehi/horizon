import Foundation
import MapboxMaps
import CoreLocation
import CoreGraphics

// Local ground meters east and south of State & Washington in Chicago.
enum MapAtlas {
    static let origin = CLLocationCoordinate2D(latitude: 41.88322, longitude: -87.62785)
    private static let reference = Projection.projectedMeters(for: origin)
    private static let scale = cos(origin.latitude * .pi / 180)
    static let metersPerPoint = Projection.metersPerPoint(for: origin.latitude, zoom: 0)

    static func local(_ coordinate: CLLocationCoordinate2D) -> CGPoint {
        let p = Projection.projectedMeters(for: coordinate)
        return CGPoint(x: (p.easting - reference.easting) * scale,
                       y: (reference.northing - p.northing) * scale)
    }

    static func coordinate(_ point: CGPoint) -> CLLocationCoordinate2D {
        Projection.coordinate(for: ProjectedMeters(northing: reference.northing - point.y / scale,
                                                    easting: reference.easting + point.x / scale))
    }

    static let start = MapPocket(center: .zero, radius: 143, seed: 0)
    static let initialPath = [
        MapPocket(center: CGPoint(x: -115, y: -40), radius: 89, seed: 1.2),
        MapPocket(center: CGPoint(x: 95, y: -8), radius: 88, seed: 2.7),
        MapPocket(center: CGPoint(x: 0, y: 105), radius: 90, seed: 3.4)
    ].reduce(start.path) { $0.union($1.path) }
}

nonisolated struct MapPocket: Equatable, Sendable {
    let center: CGPoint
    let radius: CGFloat
    let seed: CGFloat

    var bounds: CGRect {
        let r = radius * 1.4
        return CGRect(x: center.x - r, y: center.y - r, width: 2*r, height: 2*r)
    }

    // Use a stable outline for each quest area.
    func edge(_ angle: CGFloat) -> CGPoint {
        let a = angle + seed
        let ripple = 0.11 * sin(3*a + 0.6) + 0.08 * cos(5*a) + 0.045 * sin(9*a)
        let detail = 0.025 * cos(16*a) + 0.014 * sin(27*a) + 0.009 * cos(54*a)
        let distance = radius * (1 + ripple + detail)
        return CGPoint(x: center.x + distance * cos(angle), y: center.y + distance * sin(angle))
    }

    var path: CGPath {
        let path = CGMutablePath()
        path.addLines(between: (0..<180).map { edge(CGFloat($0) * .pi / 90) })
        path.closeSubpath()
        return path
    }
}
