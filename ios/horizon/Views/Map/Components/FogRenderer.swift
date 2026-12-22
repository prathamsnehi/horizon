import SwiftUI
import UIKit

// The map stays north-up. Use one ground plane for both the paths and
// Metal's inverse projection, independent of terrain tiles and building heights.
struct GroundProjection {
    var screen = CGPoint.zero
    var meters = CGPoint.zero
    var step = CGPoint(x: 1, y: 1)
    var perspective = 0.0

    init() {}

    init(bounds: CGRect, pose: MapPose, zoom: Double) {
        let pitch = pose.pitch * .pi / 180
        let scale = MapAtlas.metersPerPoint / exp2(zoom)
        screen = CGPoint(x: bounds.midX, y: bounds.midY)
        meters = MapAtlas.local(pose.center)
        step = CGPoint(x: scale, y: scale / cos(pitch))
        // Mapbox's default vertical field of view is 2 * atan(1/3).
        perspective = tan(pitch) / (1.5 * bounds.height)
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

// The annotation supplies the stacking order beneath the pins. Cancel its
// actual screen offset so Mapbox cannot translate the projected mask twice.
final class FogGuard: UIView {
    private let clouds: UIView

    init(model: MapScreenModel) {
        clouds = UIHostingConfiguration {
            DiscoveryLayer(model: model).ignoresSafeArea()
        }
        .margins(.all, 0)
        .makeContentView()
        super.init(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        clouds.traitOverrides.displayScale = 1
        clouds.contentScaleFactor = 1
        clouds.backgroundColor = .clear
        addSubview(clouds)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: 2, height: 2) }

    func align(frame: CGRect, size: CGSize) {
        let rect = CGRect(x: -frame.minX, y: -frame.minY, width: size.width, height: size.height)
        guard clouds.frame != rect else { return }
        UIView.performWithoutAnimation { clouds.frame = rect }
    }
}
