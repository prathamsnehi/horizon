import UIKit

final class MapPin: UIButton {
    enum Kind { case quest, player, overview }

    init(_ pin: Kind) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        switch pin {
        case .quest:
            // Scale around the tip, nine points above the button's bottom edge.
            let marker = CAShapeLayer()
            marker.shadowRadius = 7
            marker.shadowOpacity = 0.9
            marker.setAffineTransform(CGAffineTransform(scaleX: 1.18, y: 1.18))
            marker.bounds = CGRect(x: 0, y: 0, width: 19, height: 25)
            marker.anchorPoint = CGPoint(x: 0.5, y: 1)
            marker.position = CGPoint(x: 22, y: 35)
            marker.path = Self.shape()
            marker.fillRule = .evenOdd
            marker.shadowOffset = CGSize(width: 0, height: 1)
            marker.lineWidth = 0.7
            updateColors(of: marker)
            layer.addSublayer(marker)
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (pin: MapPin, _) in
                pin.updateColors(of: marker)
            }
        case .player, .overview:
            let diameter: CGFloat = pin == .player ? 20 : 32
            let dot = UIView(frame: CGRect(x: 0, y: 0, width: diameter, height: diameter))
            dot.center = CGPoint(x: 22, y: 22)
            dot.isUserInteractionEnabled = false
            dot.backgroundColor = .appPrimary
            dot.layer.cornerRadius = diameter / 2
            dot.layer.borderWidth = 2.5
            dot.layer.borderColor = UIColor.white.cgColor
            dot.layer.shadowColor = UIColor.appPrimary.cgColor
            dot.layer.shadowOffset = .zero
            dot.layer.shadowOpacity = 0.8
            dot.layer.shadowRadius = 7
            addSubview(dot)
            if pin == .overview {
                let icon = UIImageView(image: UIImage(systemName: "location.fill"))
                icon.tintColor = .black
                icon.center = CGPoint(x: diameter / 2, y: diameter / 2)
                dot.addSubview(icon)
            } else {
                accessibilityLabel = "Your position"
                isUserInteractionEnabled = false
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: CGSize { CGSize(width: 44, height: 44) }
    override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    private static func shape() -> CGPath {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 9.5, y: 25))
        path.addCurve(to: CGPoint(x: 0, y: 9.5), controlPoint1: CGPoint(x: 7, y: 21),
                      controlPoint2: CGPoint(x: 0, y: 15))
        path.addArc(withCenter: CGPoint(x: 9.5, y: 9.5), radius: 9.5, startAngle: .pi,
                    endAngle: 2 * .pi, clockwise: true)
        path.addCurve(to: CGPoint(x: 9.5, y: 25), controlPoint1: CGPoint(x: 19, y: 15),
                      controlPoint2: CGPoint(x: 12, y: 21))
        path.close()
        path.append(UIBezierPath(ovalIn: CGRect(x: 6, y: 6, width: 7, height: 7)))
        return path.cgPath
    }

    private func updateColors(of marker: CAShapeLayer) {
        marker.fillColor = UIColor.appPrimary.resolvedColor(with: traitCollection).cgColor
        marker.strokeColor = UIColor.appSurface.resolvedColor(with: traitCollection).cgColor
        marker.shadowColor = marker.fillColor
    }
}
