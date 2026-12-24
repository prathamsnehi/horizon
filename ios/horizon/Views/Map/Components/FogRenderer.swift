import MapKit

// The map stays north-up. Use one ground plane for both the paths and
// Metal's inverse projection, independent of terrain tiles and building heights.
struct GroundProjection: Equatable {
    var screen = CGPoint.zero
    var meters = CGPoint.zero
    var metersPerPoint = CGPoint(x: 1, y: 1)
    var perspective = 0.0

    init() {}

    // Project known ground coordinates forward. The inverse screen hit test can
    // land on a roof instead of the ground and change scale during a flat pan.
    init?(map: MKMapView, atlas: MapAtlas, pose: MapPose) {
        let origin = atlas.local(pose.center)
        let d = pose.distance * 0.06
        guard d > 0, d.isFinite else { return nil }
        func project(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let coordinate = atlas.coordinate(CGPoint(x: origin.x + x, y: origin.y + y))
            return map.convert(coordinate, toPointTo: map)
        }
        let center = map.convert(pose.center, toPointTo: map)
        // With heading locked north, east and west have the same depth.
        let halfWidth = project(d, 0).x - center.x
        let north = center.y - project(0, -d).y
        let south = project(0, d).y - center.y
        guard halfWidth > 0, north > 0, south > 0, (halfWidth + north + south).isFinite else { return nil }
        screen = center
        meters = origin
        metersPerPoint = CGPoint(x: d / halfWidth, y: d * (1 / north + 1 / south) / 2)
        perspective = (1 / north - 1 / south) / 2
    }

    func project(_ path: CGPath) -> CGPath {
        let result = CGMutablePath()
        guard abs(meters.x) < 20_000, abs(meters.y) < 20_000 else { return result }
        // Discovery paths contain only straight segments. Keep the full ring
        // outside the viewport, including vertices behind the camera.
        let pointsPerMeter = CGPoint(x: 1 / metersPerPoint.x, y: 1 / metersPerPoint.y)
        path.applyWithBlock { element in
            let item = element.pointee
            if item.type == .closeSubpath {
                result.closeSubpath()
                return
            }
            let point = item.points[0]
            let dy = (point.y - meters.y) * pointsPerMeter.y
            let depth = max(0.1, 1 - dy * perspective)
            let p = CGPoint(x: screen.x + (point.x - meters.x) * pointsPerMeter.x / depth,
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
