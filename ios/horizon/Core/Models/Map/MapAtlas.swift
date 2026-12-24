import Foundation
import MapKit

// Local ground meters east and south of the selected city's starting point.
struct MapAtlas {
    let origin: CLLocationCoordinate2D
    private let reference: MKMapPoint
    private let scale: Double

    init(_ latitude: Double, _ longitude: Double) {
        origin = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        reference = MKMapPoint(origin)
        scale = MKMetersPerMapPointAtLatitude(latitude)
    }

    func local(_ coordinate: CLLocationCoordinate2D) -> CGPoint {
        let p = MKMapPoint(coordinate)
        return CGPoint(x: (p.x - reference.x) * scale, y: (p.y - reference.y) * scale)
    }

    func mapPoint(_ point: CGPoint) -> MKMapPoint {
        MKMapPoint(x: reference.x + point.x / scale, y: reference.y + point.y / scale)
    }

    func coordinate(_ point: CGPoint) -> CLLocationCoordinate2D {
        mapPoint(point).coordinate
    }

    static let start = DiscoveryArea(center: .zero, radius: 143, seed: 0)
    static let initialPath = [
        DiscoveryArea(center: CGPoint(x: -115, y: -40), radius: 89, seed: 1.2),
        DiscoveryArea(center: CGPoint(x: 95, y: -8), radius: 88, seed: 2.7),
        DiscoveryArea(center: CGPoint(x: 0, y: 105), radius: 90, seed: 3.4)
    ].reduce(start.path) { $0.union($1.path) }
}

nonisolated struct DiscoveryArea: Equatable, Sendable {
    let center: CGPoint
    let radius: CGFloat
    let seed: CGFloat

    var bounds: CGRect {
        let r = radius * 1.4
        return CGRect(x: center.x - r, y: center.y - r, width: 2*r, height: 2*r)
    }

    // Use a stable outline for each quest area.
    private func edge(_ angle: CGFloat) -> CGPoint {
        let a = angle + seed
        let ripple = 0.11 * sin(3*a + 0.6) + 0.08 * cos(5*a) + 0.045 * sin(9*a)
        let detail = 0.025 * cos(16*a) + 0.014 * sin(27*a) + 0.009 * cos(54*a)
        let distance = radius * (1 + ripple + detail)
        return CGPoint(x: center.x + distance * cos(angle), y: center.y + distance * sin(angle))
    }

    var path: CGPath {
        let path = CGMutablePath()
        let vertexCount = 180
        let angleStep = 2 * CGFloat.pi / CGFloat(vertexCount)
        path.addLines(between: (0..<vertexCount).map { edge(CGFloat($0) * angleStep) })
        path.closeSubpath()
        return path
    }
}
