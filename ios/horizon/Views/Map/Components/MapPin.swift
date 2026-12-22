import UIKit

enum MapMarker: Hashable {
    case quest(MapQuest), player, overview

    var label: String {
        switch self {
        case .quest(let quest): quest.place
        case .player: "Your position"
        case .overview: "Explore Chicago"
        }
    }
}

final class MapPin: UIButton {
    private let marker = CAShapeLayer()

    init(_ pin: MapMarker, selected: Bool) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        accessibilityLabel = pin.label
        switch pin {
        case .quest:
            // Scale around the tip, nine points above the button's bottom edge.
            isSelected = selected
            marker.bounds = CGRect(x: 0, y: 0, width: 19, height: 25)
            marker.anchorPoint = CGPoint(x: 0.5, y: 1)
            marker.position = CGPoint(x: 22, y: 35)
            marker.path = Self.shape()
            marker.fillRule = .evenOdd
            marker.shadowOffset = CGSize(width: 0, height: 1)
            marker.lineWidth = 0.7
            updateMarker()
            layer.addSublayer(marker)
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (pin: MapPin, _) in
                pin.updateMarker()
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

    private func updateMarker() {
        let color: UIColor = isSelected ? .appPrimary : .appPrimaryText
        marker.fillColor = color.resolvedColor(with: traitCollection).cgColor
        marker.strokeColor = UIColor.appSurface.resolvedColor(with: traitCollection).cgColor
        marker.shadowColor = (isSelected ? UIColor.appPrimary : .black).cgColor
        marker.shadowRadius = isSelected ? 7 : 2
        marker.shadowOpacity = isSelected ? 0.9 : 0.45
        let scale: CGFloat = isSelected ? 1.18 : 1
        marker.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    }

    func setSelected(_ selected: Bool, reducedMotion: Bool) {
        guard isSelected != selected else { return }
        isSelected = selected
        CATransaction.begin()
        CATransaction.setDisableActions(reducedMotion)
        CATransaction.setAnimationDuration(0.2)
        updateMarker()
        CATransaction.commit()
    }
}
