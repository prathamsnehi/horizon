import SwiftUI
import MapKit

// The map stays north-up. Use one ground plane for both the paths and
// Metal's inverse projection, independent of terrain tiles and building heights.
struct GroundProjection {
    var screen = CGPoint.zero
    var meters = CGPoint.zero
    var step = CGPoint(x: 1, y: 1)
    var perspective = 0.0

    init() {}

    // Project known ground coordinates forward. The inverse screen hit test can
    // land on a roof instead of the ground and change scale during a flat pan.
    init?(map: MKMapView, atlas: MapAtlas) {
        let camera = map.camera
        let origin = atlas.local(camera.centerCoordinate)
        let d = camera.centerCoordinateDistance * 0.06
        guard d > 0, d.isFinite else { return nil }
        func project(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let coordinate = atlas.coordinate(CGPoint(x: origin.x + x, y: origin.y + y))
            return map.convert(coordinate, toPointTo: map)
        }
        let center = project(0, 0)
        let width = project(d, 0).x - project(-d, 0).x
        let north = center.y - project(0, -d).y
        let south = project(0, d).y - center.y
        guard width > 0, north > 0, south > 0, (width + north + south).isFinite else { return nil }
        screen = center
        meters = origin
        step = CGPoint(x: 2 * d / width, y: d * (1 / north + 1 / south) / 2)
        perspective = (1 / north - 1 / south) / 2
    }

    func project(_ path: CGPath) -> CGPath {
        let result = CGMutablePath()
        guard abs(meters.x) < 20_000, abs(meters.y) < 20_000 else { return result }
        // Discovery paths contain only straight segments. Keep the full ring
        // outside the viewport, including vertices behind the camera.
        path.applyWithBlock { element in
            let item = element.pointee
            if item.type == .closeSubpath {
                result.closeSubpath()
                return
            }
            let point = item.points[0]
            let dy = (point.y - meters.y) / step.y
            let depth = max(0.1, 1 - dy * perspective)
            let p = CGPoint(x: screen.x + (point.x - meters.x) / step.x / depth,
                            y: screen.y + dy / depth)
            if item.type == .moveToPoint {
                result.move(to: p)
            } else {
                result.addLine(to: p)
            }
        }
        return result
    }
}
