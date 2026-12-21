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
    enum Status {
        case available, locked, selected, completed
    }

    private let marker = CAShapeLayer()
    private let check = CAShapeLayer()
    private var status: Status?

    init(_ pin: MapMarker) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        accessibilityLabel = pin.label
        switch pin {
        case .quest:
            // The bottom anchor is nine points below the tip. All selection
            // and reveal transforms pivot on that tip.
            marker.bounds = CGRect(x: 0, y: 0, width: 19, height: 25)
            marker.anchorPoint = CGPoint(x: 0.5, y: 1)
            marker.position = CGPoint(x: 22, y: 35)
            marker.fillRule = .evenOdd
            marker.shadowOffset = CGSize(width: 0, height: 1)
            marker.lineWidth = 0.7
            layer.addSublayer(marker)
            let tick = UIBezierPath()
            tick.move(to: CGPoint(x: 5.7, y: 9.5))
            tick.addLine(to: CGPoint(x: 8.4, y: 12.2))
            tick.addLine(to: CGPoint(x: 13.6, y: 6.8))
            check.path = tick.cgPath
            check.strokeColor = UIColor.black.cgColor
            check.fillColor = nil
            check.lineWidth = 2
            check.lineJoin = .round
            check.lineCap = .round
            marker.addSublayer(check)
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (pin: MapPin, _) in
                if let status = pin.status { pin.updateColor(status) }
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

    private static func shape(completed: Bool) -> CGPath {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 9.5, y: 25))
        path.addCurve(to: CGPoint(x: 0, y: 9.5), controlPoint1: CGPoint(x: 7, y: 21),
                      controlPoint2: CGPoint(x: 0, y: 15))
        path.addArc(withCenter: CGPoint(x: 9.5, y: 9.5), radius: 9.5, startAngle: .pi,
                    endAngle: 2 * .pi, clockwise: true)
        path.addCurve(to: CGPoint(x: 9.5, y: 25), controlPoint1: CGPoint(x: 19, y: 15),
                      controlPoint2: CGPoint(x: 12, y: 21))
        path.close()
        if !completed { path.append(UIBezierPath(ovalIn: CGRect(x: 6, y: 6, width: 7, height: 7))) }
        return path.cgPath
    }

    private func updateColor(_ status: Status) {
        let color: UIColor = switch status {
        case .available: .appPrimaryText
        case .locked: .appSecondaryText
        case .selected, .completed: .appPrimary
        }
        marker.fillColor = color.resolvedColor(with: traitCollection).cgColor
        marker.strokeColor = UIColor.appSurface.resolvedColor(with: traitCollection).cgColor
        marker.shadowColor = (status == .selected ? UIColor.appPrimary : .black).cgColor
    }

    func style(_ next: Status, progress: CGFloat, reducedMotion: Bool) {
        let changed = status != next
        guard changed || next == .selected else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(reducedMotion || status == nil || !changed)
        CATransaction.setAnimationDuration(0.2)
        if changed {
            marker.path = Self.shape(completed: next == .completed)
            check.isHidden = next != .completed
            updateColor(next)
            marker.shadowRadius = next == .selected ? 7 : 2
            marker.shadowOpacity = next == .selected ? 0.9 : 0.45
            accessibilityValue = switch next {
            case .available: "Available"
            case .locked: "Locked"
            case .completed: "Completed"
            case .selected: "Selected"
            }
            status = next
        }
        let scale: CGFloat = switch next {
        case .available: 1
        case .locked: 0.66
        case .completed: 0.8
        case .selected: 1.18
        }
        let fade = max(0, 1 - progress * 8)
        let size = scale * (reducedMotion ? 1 : max(0.01, fade))
        marker.setAffineTransform(CGAffineTransform(scaleX: size, y: size))
        marker.opacity = Float(fade)
        CATransaction.commit()
    }
}
