import UIKit
import CoreLocation

// Inverse perspective for the north-up Metal effects. Sample Mapbox’s
// ground plane so the shaders don't need to assume a particular field of view.
struct GroundProjection {
    var screen = CGPoint.zero
    var meters = CGPoint.zero
    var step = CGPoint(x: 1, y: 1)
    var perspective = 0.0

    init() {}

    init(bounds: CGRect, coordinate: (CGPoint) -> CLLocationCoordinate2D) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let d = min(bounds.width, bounds.height) * 0.3
        let origin = MapAtlas.local(coordinate(center))
        let east = MapAtlas.local(coordinate(CGPoint(x: center.x + d, y: center.y))).x - origin.x
        let north = origin.y - MapAtlas.local(coordinate(CGPoint(x: center.x, y: center.y - d))).y
        let south = MapAtlas.local(coordinate(CGPoint(x: center.x, y: center.y + d))).y - origin.y
        guard d > 0, east > 0, north > 0, south > 0, (east + north + south).isFinite else { return }
        screen = center
        meters = origin
        step = CGPoint(x: east / d, y: 2 * north * south / ((north + south) * d))
        perspective = (north - south) / ((north + south) * d)
    }
}

// A non-tiled, overscanned backstop aligned to a native map annotation.
// The vector polygon remains in place behind it when a view is recycled.
final class FogGuard: UIView {
    private let curtain = CAShapeLayer()
    private let rim = CAShapeLayer()

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        isUserInteractionEnabled = false
        curtain.fillRule = .evenOdd
        rim.fillColor = nil
        rim.strokeColor = UIColor.appPrimary.withAlphaComponent(0.8).cgColor
        rim.shadowColor = UIColor.appPrimary.cgColor
        rim.shadowOffset = .zero
        rim.shadowOpacity = 0.6
        layer.addSublayer(curtain)
        layer.addSublayer(rim)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: 2, height: 2) }

    func setFogColor(_ color: UIColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        curtain.fillColor = color.cgColor
        CATransaction.commit()
    }

    func sync(_ footprint: CGPath, anchor: CGPoint, bounds: CGRect) {
        let path = CGMutablePath()
        path.addRect(bounds.insetBy(dx: -4096, dy: -4096))
        path.addPath(footprint)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let offset = CGPoint(x: 1 - anchor.x, y: 1 - anchor.y)
        curtain.position = offset
        curtain.path = path
        rim.position = offset
        rim.path = footprint
        rim.lineWidth = 1.25
        rim.shadowRadius = 5
        CATransaction.commit()
    }
}
