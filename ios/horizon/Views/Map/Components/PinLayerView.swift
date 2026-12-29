//
//  PinLayerView.swift
//  horizon
//
//  Pooled pass-through UIKit pin overlay sitting strictly ABOVE the Metal fog
//  layer (and below Apple Maps attribution) for street/city zoom (< 38 km).
//  Unmistakable 3-type visual grammar:
//  - Active Pinned Sidequest: sculpted warm-peach teardrop (flag.fill), label
//    chip shown ONLY when selected.
//  - Live Drop: frosted obsidian glass capsule with subtle champagne border,
//    calm breathing glow, and live timer (⚡ 4h).
//  - Completed Memory: quiet 9pt pearl dot (>= 3.5 km) morphing smoothly into
//    42pt white-framed Apple Photos tile (<= 1.2 km), with warm-slate checkmark
//    fallback when photo-less and Apple Photos stack clusters (> 3.2 km).
//

import CoreLocation
import MapKit
import UIKit

@MainActor
final class PinLayerView: UIView {
    var onSelectActivePin: ((UUID) -> Void)?
    var onSelectCompletedPin: ((UUID) -> Void)?
    var onSelectCluster: ((CLLocationCoordinate2D) -> Void)?

    private var activeViews: [UUID: ActiveSidequestPinView] = [:]
    private var liveDropViews: [UUID: LiveDropBeaconPinView] = [:]
    private var memoryViews: [UUID: MemoryPhotoPinView] = [:]
    private var clusterViews: [String: MemoryClusterPinView] = [:]
    private let playerDot = PlayerLocationDotView()
    private let tapPulseRing = TapTargetRingView()

    private var reducedMotion = false

    fileprivate static var mapAccent: UIColor {
        UIColor(resource: .appPrimary)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false

        playerDot.layer.zPosition = 50
        playerDot.isHidden = true
        addSubview(playerDot)

        tapPulseRing.layer.zPosition = 45
        tapPulseRing.isHidden = true
        addSubview(tapPulseRing)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Pass touches through empty areas and test visible interactive pins in
    /// strict visual z-order (highest zPosition wins).
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden else { return nil }
        let ordered = subviews
            .filter { !$0.isHidden && $0.isUserInteractionEnabled && $0.alpha > 0.05 }
            .sorted { $0.layer.zPosition > $1.layer.zPosition }
        for subview in ordered {
            let local = convert(point, to: subview)
            if let hit = subview.hitTest(local, with: event) {
                return hit
            }
        }
        return nil
    }

    func update(
        on map: MKMapView,
        distance: Double,
        canSelectPins: Bool,
        activePins: [MapPinSnapshot],
        liveDropPins: [MapPinSnapshot],
        completedPins: [MapPinSnapshot],
        userLocation: CLLocationCoordinate2D?,
        tappedDimCoordinate: CLLocationCoordinate2D?,
        selectedPinID: UUID?,
        reducedMotion: Bool
    ) {
        self.reducedMotion = reducedMotion
        guard !map.bounds.isEmpty else { return }

        let visibleInFogRegime = distance < 38_000
        isHidden = !visibleInFogRegime
        guard visibleInFogRegime else { return }

        // Individual pins remain visible in City, but only clusters handle taps there.
        func updateSelection(_ pin: UIButton) {
            pin.isUserInteractionEnabled = canSelectPins
            pin.isAccessibilityElement = canSelectPins
        }

        // 1. User live location dot
        if let userLocation, CLLocationCoordinate2DIsValid(userLocation) {
            let pt = map.convert(userLocation, toPointTo: self)
            playerDot.isHidden = !bounds.insetBy(dx: -30, dy: -30).contains(pt)
            if !playerDot.isHidden { playerDot.center = pt }
        } else {
            playerDot.isHidden = true
        }

        // 2. Dim-fog tap target ring
        if let tappedDimCoordinate, CLLocationCoordinate2DIsValid(tappedDimCoordinate) {
            let pt = map.convert(tappedDimCoordinate, toPointTo: self)
            tapPulseRing.isHidden = !bounds.insetBy(dx: -40, dy: -40).contains(pt)
            if !tapPulseRing.isHidden {
                tapPulseRing.center = pt
                tapPulseRing.setAnimating(!reducedMotion)
            }
        } else {
            tapPulseRing.isHidden = true
            tapPulseRing.setAnimating(false)
        }

        // 3. Active Sidequest Teardrop Pins
        let activeIDs = Set(activePins.map(\.id))
        for (id, view) in activeViews where !activeIDs.contains(id) {
            view.removeFromSuperview()
            activeViews[id] = nil
        }
        for pin in activePins {
            let view = activeViews[pin.id] ?? {
                let v = ActiveSidequestPinView()
                v.addAction(UIAction { [weak self] _ in
                    self?.onSelectActivePin?(pin.id)
                }, for: .touchUpInside)
                addSubview(v)
                activeViews[pin.id] = v
                return v
            }()
            updateSelection(view)
            let pt = map.convert(pin.coordinate, toPointTo: self)
            let onScreen = bounds.insetBy(dx: -44, dy: -44).contains(pt)
            view.isHidden = !onScreen
            if onScreen {
                let isSelected = pin.id == selectedPinID
                view.center = CGPoint(x: pt.x, y: pt.y - 18)
                view.layer.zPosition = isSelected ? 42 : 24
                view.configure(selected: isSelected, label: pin.placeDisplayName)
            }
        }

        // 4. Live Drop Frosted Obsidian Capsules
        let liveIDs = Set(liveDropPins.map(\.id))
        for (id, view) in liveDropViews where !liveIDs.contains(id) {
            view.removeFromSuperview()
            liveDropViews[id] = nil
        }
        for pin in liveDropPins {
            let view = liveDropViews[pin.id] ?? {
                let v = LiveDropBeaconPinView()
                v.addAction(UIAction { [weak self] _ in
                    self?.onSelectActivePin?(pin.id)
                }, for: .touchUpInside)
                addSubview(v)
                liveDropViews[pin.id] = v
                return v
            }()
            updateSelection(view)
            let pt = map.convert(pin.coordinate, toPointTo: self)
            let onScreen = bounds.insetBy(dx: -48, dy: -44).contains(pt)
            view.isHidden = !onScreen
            if onScreen {
                let isSelected = pin.id == selectedPinID
                let expiresAt: Date? = {
                    if case .liveDrop(let exp) = pin.kind { return exp }
                    return nil
                }()
                view.configure(
                    selected: isSelected,
                    animated: !reducedMotion,
                    expiresAt: expiresAt,
                    label: "Live Drop: \(pin.placeDisplayName)"
                )
                view.center = pt
                view.layer.zPosition = isSelected ? 44 : 30
            }
        }

        // 5. Completed Memory Pins — Pan-Invariant Mercator Grid Clustering + Dot <-> Photo Morph
        let morph: CGFloat = {
            if distance >= 3_500 { return 0 }
            if distance <= 1_200 { return 1 }
            let t = (log2(3_500) - log2(distance)) / (log2(3_500) - log2(1_200))
            return CGFloat(max(0, min(1, t)))
        }()

        let visibleCompleted = completedPins.compactMap { pin -> (pin: MapPinSnapshot, point: CGPoint)? in
            let pt = map.convert(pin.coordinate, toPointTo: self)
            guard bounds.insetBy(dx: -48, dy: -48).contains(pt) else { return nil }
            return (pin, pt)
        }

        var singlePins: [(pin: MapPinSnapshot, point: CGPoint)] = []
        var clusters: [(key: String, pins: [MapPinSnapshot], centerCoord: CLLocationCoordinate2D, point: CGPoint)] = []

        if distance > 3_200 && visibleCompleted.count > 1 {
            let zoomBucket = max(1, Int(log2(max(100, distance)).rounded()))
            let cellSize = Double(1 << min(20, zoomBucket + 3))
            var buckets: [String: [(pin: MapPinSnapshot, point: CGPoint)]] = [:]
            for entry in visibleCompleted {
                let mp = MKMapPoint(entry.pin.coordinate)
                let gx = Int(floor(mp.x / cellSize))
                let gy = Int(floor(mp.y / cellSize))
                buckets["\(zoomBucket):\(gx):\(gy)", default: []].append(entry)
            }
            for (key, group) in buckets {
                if group.count == 1, let only = group.first {
                    singlePins.append(only)
                } else {
                    let count = Double(group.count)
                    let avgLat = group.reduce(0.0) { $0 + $1.pin.latitude } / count
                    let avgLon = group.reduce(0.0) { $0 + $1.pin.longitude } / count
                    let coord = CLLocationCoordinate2D(latitude: avgLat, longitude: avgLon)
                    let pt = map.convert(coord, toPointTo: self)
                    clusters.append((key, group.map(\.pin), coord, pt))
                }
            }
        } else {
            singlePins = visibleCompleted
        }

        let shownMemoryIDs = Set(singlePins.map(\.pin.id))
        for (id, view) in memoryViews where !shownMemoryIDs.contains(id) {
            view.removeFromSuperview()
            memoryViews[id] = nil
        }

        let topSafe = map.layoutMargins.top
        let bottomSafe = bounds.height - map.layoutMargins.bottom

        for entry in singlePins {
            let pin = entry.pin
            let view = memoryViews[pin.id] ?? {
                let v = MemoryPhotoPinView(questID: pin.id)
                v.addAction(UIAction { [weak self] _ in
                    self?.onSelectCompletedPin?(pin.id)
                }, for: .touchUpInside)
                addSubview(v)
                memoryViews[pin.id] = v
                return v
            }()
            updateSelection(view)
            view.isHidden = false
            let centerY = entry.point.y - morph * 21
            view.center = CGPoint(x: entry.point.x, y: centerY)
            view.layer.zPosition = 5 + morph * 5

            // Gently fade completed photo tiles near screen/safe-area edges so they never clip sharply.
            let edgeFadeTop = min(1, max(0, (centerY - (topSafe - 8)) / 20))
            let edgeFadeBottom = min(1, max(0, ((bottomSafe + 10) - centerY) / 20))
            let edgeFadeX = min(1, max(0, min(entry.point.x + 8, bounds.width - entry.point.x + 8) / 20))
            view.alpha = min(edgeFadeTop, min(edgeFadeBottom, edgeFadeX))

            view.configure(
                morph: morph,
                thumbnailData: pin.coverThumbnailData,
                label: "Visited: \(pin.placeDisplayName)"
            )
        }

        let shownClusterKeys = Set(clusters.map(\.key))
        for (key, view) in clusterViews where !shownClusterKeys.contains(key) {
            view.removeFromSuperview()
            clusterViews[key] = nil
        }
        for cluster in clusters {
            let view = clusterViews[cluster.key] ?? {
                let v = MemoryClusterPinView()
                addSubview(v)
                clusterViews[cluster.key] = v
                return v
            }()
            view.isHidden = false
            view.center = cluster.point
            view.layer.zPosition = 12
            let firstThumb = cluster.pins.first(where: { $0.coverThumbnailData != nil })
            view.configure(
                count: cluster.pins.count,
                previewQuestID: firstThumb?.id,
                previewData: firstThumb?.coverThumbnailData
            ) { [weak self] in
                self?.onSelectCluster?(cluster.centerCoord)
            }
        }
    }
}

// MARK: - Active Pinned Sidequest (Sculpted Teardrop + Selected-Only Chip)

private final class ActiveSidequestPinView: UIButton {
    private let pinContainer = UIView()
    private let focusHalo = UIView()
    private let teardropLayer = CAShapeLayer()
    private let flagIcon = UIImageView()
    private let selectedChip = UIView()
    private let selectedChipLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        clipsToBounds = false

        let accent = PinLayerView.mapAccent

        pinContainer.frame = bounds
        pinContainer.isUserInteractionEnabled = false
        addSubview(pinContainer)

        focusHalo.frame = CGRect(x: 3, y: 1, width: 38, height: 38)
        focusHalo.layer.cornerRadius = 19
        focusHalo.backgroundColor = accent.withAlphaComponent(0.28)
        focusHalo.alpha = 0
        pinContainer.addSubview(focusHalo)

        teardropLayer.path = Self.makeTeardropPath().cgPath
        teardropLayer.fillColor = accent.cgColor
        teardropLayer.strokeColor = UIColor.white.cgColor
        teardropLayer.lineWidth = 2.0
        teardropLayer.lineJoin = .round
        teardropLayer.shadowColor = UIColor.black.cgColor
        teardropLayer.shadowOpacity = 0.36
        teardropLayer.shadowRadius = 6
        teardropLayer.shadowOffset = CGSize(width: 0, height: 3)
        pinContainer.layer.addSublayer(teardropLayer)

        let cfg = UIImage.SymbolConfiguration(pointSize: 12.5, weight: .semibold)
        flagIcon.image = UIImage(systemName: "flag.fill", withConfiguration: cfg)
        flagIcon.tintColor = UIColor(red: 0.094, green: 0.078, blue: 0.071, alpha: 1.0)
        flagIcon.contentMode = .scaleAspectFit
        flagIcon.frame = CGRect(x: 15, y: 11, width: 14, height: 14)
        pinContainer.addSubview(flagIcon)

        selectedChip.backgroundColor = UIColor(red: 0.071, green: 0.086, blue: 0.125, alpha: 0.88)
        selectedChip.layer.cornerRadius = 9
        selectedChip.layer.borderWidth = 0.5
        selectedChip.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        selectedChip.isUserInteractionEnabled = false
        selectedChip.isHidden = true
        addSubview(selectedChip)

        selectedChipLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        selectedChipLabel.textColor = .white
        selectedChipLabel.lineBreakMode = .byTruncatingTail
        selectedChip.addSubview(selectedChipLabel)
    }

    required init?(coder: NSCoder) { fatalError() }

    private static func makeTeardropPath() -> UIBezierPath {
        // 30×36 sculpted balloon teardrop centered at x = 22, bulb top at y = 4, tip at y = 40.
        let path = UIBezierPath()
        let cx: CGFloat = 22
        let cy: CGFloat = 18
        let r: CGFloat = 14
        let tipY: CGFloat = 40

        path.move(to: CGPoint(x: cx, y: tipY))
        path.addCurve(
            to: CGPoint(x: cx - r, y: cy),
            controlPoint1: CGPoint(x: cx - 3.5, y: tipY - 6),
            controlPoint2: CGPoint(x: cx - r, y: cy + 8)
        )
        path.addArc(
            withCenter: CGPoint(x: cx, y: cy),
            radius: r,
            startAngle: .pi,
            endAngle: 0,
            clockwise: true
        )
        path.addCurve(
            to: CGPoint(x: cx, y: tipY),
            controlPoint1: CGPoint(x: cx + r, y: cy + 8),
            controlPoint2: CGPoint(x: cx + 3.5, y: tipY - 6)
        )
        path.close()
        return path
    }

    func configure(selected: Bool, label: String) {
        accessibilityLabel = label
        let scale: CGFloat = selected ? 1.18 : 1.0
        pinContainer.transform = CGAffineTransform(scaleX: scale, y: scale)
        focusHalo.alpha = selected ? 1.0 : 0.0

        selectedChip.isHidden = !selected
        if selected {
            selectedChipLabel.text = label
            let maxTextW: CGFloat = 134
            let fit = selectedChipLabel.sizeThatFits(CGSize(width: maxTextW, height: 18))
            let textW = min(maxTextW, ceil(fit.width))
            let chipW = textW + 16
            let chipH: CGFloat = 20
            selectedChip.frame = CGRect(x: (bounds.width - chipW) / 2, y: 46, width: chipW, height: chipH)
            selectedChipLabel.frame = CGRect(x: 8, y: (chipH - fit.height) / 2, width: textW, height: fit.height)
        }
    }
}

// MARK: - Live Drop Frosted Obsidian Capsule

private final class LiveDropBeaconPinView: UIButton {
    private let pill = UIView()
    private let boltIcon = UIImageView()
    private let timerLabel = UILabel()
    private var isBreathing = false

    private static let gold = UIColor(red: 0.965, green: 0.784, blue: 0.431, alpha: 1.0) // #F6C86E
    private static let champagne = UIColor(red: 1.0, green: 0.894, blue: 0.710, alpha: 1.0) // #FFE4B5

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 64, height: 44))

        pill.backgroundColor = UIColor(red: 0.071, green: 0.086, blue: 0.125, alpha: 0.90)
        pill.layer.cornerRadius = 14
        pill.layer.borderWidth = 1.0
        pill.layer.borderColor = Self.champagne.withAlphaComponent(0.55).cgColor
        pill.layer.shadowColor = Self.gold.cgColor
        pill.layer.shadowOpacity = 0.35
        pill.layer.shadowRadius = 7
        pill.layer.shadowOffset = .zero
        pill.isUserInteractionEnabled = false
        addSubview(pill)

        let cfg = UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        boltIcon.image = UIImage(systemName: "bolt.fill", withConfiguration: cfg)
        boltIcon.tintColor = Self.gold
        boltIcon.contentMode = .scaleAspectFit
        pill.addSubview(boltIcon)

        timerLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .bold)
        timerLabel.textColor = UIColor.white.withAlphaComponent(0.95)
        pill.addSubview(timerLabel)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(selected: Bool, animated: Bool, expiresAt: Date?, label: String) {
        accessibilityLabel = label
        timerLabel.text = Self.compactCountdown(until: expiresAt)
        timerLabel.sizeToFit()

        let padX: CGFloat = 9
        let iconW: CGFloat = 11
        let gap: CGFloat = 4
        let pillH: CGFloat = 28
        let pillW = max(56, padX * 2 + iconW + gap + ceil(timerLabel.bounds.width))

        let buttonW = max(58, pillW)
        if abs(bounds.width - buttonW) > 0.5 {
            bounds = CGRect(x: 0, y: 0, width: buttonW, height: 44)
        }
        pill.frame = CGRect(x: (bounds.width - pillW) / 2, y: (bounds.height - pillH) / 2, width: pillW, height: pillH)
        boltIcon.frame = CGRect(x: padX, y: (pillH - 12) / 2, width: iconW, height: 12)
        timerLabel.frame = CGRect(
            x: boltIcon.frame.maxX + gap,
            y: (pillH - timerLabel.bounds.height) / 2,
            width: timerLabel.bounds.width,
            height: timerLabel.bounds.height
        )

        let scale: CGFloat = selected ? 1.12 : 1.0
        transform = CGAffineTransform(scaleX: scale, y: scale)
        pill.layer.borderColor = Self.champagne.withAlphaComponent(selected ? 0.95 : 0.55).cgColor

        if animated && !isBreathing {
            isBreathing = true
            let glow = CABasicAnimation(keyPath: "shadowOpacity")
            glow.fromValue = 0.25
            glow.toValue = 0.72
            glow.duration = 3.2
            glow.autoreverses = true
            glow.repeatCount = .infinity
            glow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pill.layer.add(glow, forKey: "liveGlow")
        } else if !animated && isBreathing {
            isBreathing = false
            pill.layer.removeAnimation(forKey: "liveGlow")
            pill.layer.shadowOpacity = 0.42
        }
    }

    private static func compactCountdown(until expiresAt: Date?) -> String {
        guard let expiresAt else { return "Live" }
        let rem = expiresAt.timeIntervalSinceNow
        guard rem > 0 else { return "Live" }
        if rem >= 3_600 {
            return "\(Int(ceil(rem / 3_600)))h"
        }
        return "\(max(1, Int(rem / 60)))m"
    }
}

// MARK: - Apple Photos–Style Zoom-Morphing Completed Memory Pin

private final class MemoryPhotoPinView: UIButton {
    private let questID: UUID
    private let dotView = UIView()
    private let photoContainer = UIView()
    private let photoFrame = UIView()
    private let photoImageView = UIImageView()
    private let fallbackCheckIcon = UIImageView()
    private let nibLayer = CAShapeLayer()
    private var loadedByteCount: Int?
    private var loadTask: Task<Void, Never>?

    init(questID: UUID) {
        self.questID = questID
        super.init(frame: CGRect(x: 0, y: 0, width: 52, height: 54))

        let accent = PinLayerView.mapAccent

        dotView.frame = CGRect(x: 21.5, y: 22.5, width: 9, height: 9)
        dotView.layer.cornerRadius = 4.5
        dotView.backgroundColor = .white
        dotView.layer.borderWidth = 1.5
        dotView.layer.borderColor = accent.cgColor
        dotView.layer.shadowColor = UIColor.black.cgColor
        dotView.layer.shadowOpacity = 0.40
        dotView.layer.shadowRadius = 3
        dotView.layer.shadowOffset = CGSize(width: 0, height: 1)
        dotView.isUserInteractionEnabled = false
        addSubview(dotView)

        photoContainer.frame = CGRect(x: 5, y: 4, width: 42, height: 46)
        photoContainer.isUserInteractionEnabled = false
        photoContainer.alpha = 0
        addSubview(photoContainer)

        let nibPath = UIBezierPath()
        nibPath.move(to: CGPoint(x: 17, y: 41.5))
        nibPath.addLine(to: CGPoint(x: 25, y: 41.5))
        nibPath.addLine(to: CGPoint(x: 21, y: 45.5))
        nibPath.close()
        nibLayer.path = nibPath.cgPath
        nibLayer.fillColor = UIColor.white.cgColor
        photoContainer.layer.addSublayer(nibLayer)

        photoFrame.frame = CGRect(x: 0, y: 0, width: 42, height: 42)
        photoFrame.layer.cornerRadius = 11
        photoFrame.backgroundColor = UIColor(red: 0.122, green: 0.153, blue: 0.200, alpha: 1.0) // #1F2733
        photoFrame.layer.borderWidth = 2.0
        photoFrame.layer.borderColor = UIColor.white.cgColor
        photoFrame.layer.shadowColor = UIColor.black.cgColor
        photoFrame.layer.shadowOpacity = 0.32
        photoFrame.layer.shadowRadius = 6
        photoFrame.layer.shadowOffset = CGSize(width: 0, height: 2)
        photoContainer.addSubview(photoFrame)

        let cfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        fallbackCheckIcon.image = UIImage(systemName: "checkmark", withConfiguration: cfg)
        fallbackCheckIcon.tintColor = accent
        fallbackCheckIcon.contentMode = .scaleAspectFit
        fallbackCheckIcon.frame = CGRect(x: 12, y: 12, width: 18, height: 18)
        photoFrame.addSubview(fallbackCheckIcon)

        photoImageView.frame = photoFrame.bounds.insetBy(dx: 2, dy: 2)
        photoImageView.layer.cornerRadius = 9
        photoImageView.clipsToBounds = true
        photoImageView.contentMode = .scaleAspectFill
        photoFrame.addSubview(photoImageView)
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { loadTask?.cancel() }

    func configure(morph: CGFloat, thumbnailData: Data?, label: String) {
        accessibilityLabel = label
        dotView.alpha = max(0, 1 - morph * 1.6)
        photoContainer.alpha = morph
        let scale = 0.45 + 0.55 * morph
        photoContainer.transform = CGAffineTransform(scaleX: scale, y: scale)

        let incomingBytes = thumbnailData?.count
        if incomingBytes != loadedByteCount {
            loadTask?.cancel()
            loadedByteCount = incomingBytes
            if let data = thumbnailData {
                if let hit = PhotoCache.cachedImage(id: questID, maxPixelSize: 140) {
                    photoImageView.image = hit
                    fallbackCheckIcon.isHidden = true
                } else {
                    let id = questID
                    loadTask = Task { @MainActor [weak self] in
                        let img = await PhotoCache.thumbnail(for: data, id: id, maxPixelSize: 140)
                        guard !Task.isCancelled else { return }
                        self?.photoImageView.image = img
                        self?.fallbackCheckIcon.isHidden = (img != nil)
                    }
                }
            } else {
                photoImageView.image = nil
                fallbackCheckIcon.isHidden = false
            }
        }
    }
}

// MARK: - Completed Memory Photo-Stack Cluster Pin

private final class MemoryClusterPinView: UIButton {
    private let card = UIView()
    private let previewImageView = UIImageView()
    private let fallbackIcon = UIImageView()
    private let badge = UIView()
    private let countLabel = UILabel()
    private var tapHandler: (() -> Void)?
    private var loadedPreviewID: UUID?
    private var loadTask: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))

        let accent = PinLayerView.mapAccent

        card.frame = CGRect(x: 5, y: 6, width: 34, height: 34)
        card.layer.cornerRadius = 9
        card.backgroundColor = UIColor(red: 0.122, green: 0.153, blue: 0.200, alpha: 1.0)
        card.layer.borderWidth = 2.0
        card.layer.borderColor = UIColor.white.cgColor
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.34
        card.layer.shadowRadius = 5
        card.layer.shadowOffset = CGSize(width: 0, height: 2)
        card.isUserInteractionEnabled = false
        addSubview(card)

        let cfg = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        fallbackIcon.image = UIImage(systemName: "photo.on.rectangle", withConfiguration: cfg)
        fallbackIcon.tintColor = accent
        fallbackIcon.contentMode = .scaleAspectFit
        fallbackIcon.frame = CGRect(x: 8, y: 8, width: 18, height: 18)
        card.addSubview(fallbackIcon)

        previewImageView.frame = card.bounds.insetBy(dx: 2, dy: 2)
        previewImageView.layer.cornerRadius = 7
        previewImageView.clipsToBounds = true
        previewImageView.contentMode = .scaleAspectFill
        card.addSubview(previewImageView)

        badge.backgroundColor = UIColor(red: 0.071, green: 0.086, blue: 0.125, alpha: 0.92)
        badge.layer.cornerRadius = 9
        badge.layer.borderWidth = 1.0
        badge.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        badge.isUserInteractionEnabled = false
        addSubview(badge)

        countLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .bold)
        countLabel.textColor = .white
        countLabel.textAlignment = .center
        badge.addSubview(countLabel)

        addAction(UIAction { [weak self] _ in
            self?.tapHandler?()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { loadTask?.cancel() }

    func configure(count: Int, previewQuestID: UUID?, previewData: Data?, onTap: @escaping () -> Void) {
        countLabel.text = "\(count)"
        countLabel.sizeToFit()
        let badgeW = max(18, ceil(countLabel.bounds.width) + 8)
        badge.frame = CGRect(x: bounds.width - badgeW - 1, y: 1, width: badgeW, height: 18)
        countLabel.frame = badge.bounds

        accessibilityLabel = "\(count) visited places"
        tapHandler = onTap

        if previewQuestID != loadedPreviewID {
            loadTask?.cancel()
            loadedPreviewID = previewQuestID
            if let id = previewQuestID, let data = previewData {
                if let hit = PhotoCache.cachedImage(id: id, maxPixelSize: 100) {
                    previewImageView.image = hit
                    fallbackIcon.isHidden = true
                } else {
                    loadTask = Task { @MainActor [weak self] in
                        let img = await PhotoCache.thumbnail(for: data, id: id, maxPixelSize: 100)
                        guard !Task.isCancelled else { return }
                        self?.previewImageView.image = img
                        self?.fallbackIcon.isHidden = (img != nil)
                    }
                }
            } else {
                previewImageView.image = nil
                fallbackIcon.isHidden = false
            }
        }
    }
}

// MARK: - User Live Location Dot & Dim-Fog Tap Target Ring

private final class PlayerLocationDotView: UIView {
    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        isUserInteractionEnabled = false
        backgroundColor = .systemBlue
        layer.cornerRadius = 10
        layer.borderWidth = 3
        layer.borderColor = UIColor.white.cgColor
        layer.shadowColor = UIColor.systemBlue.cgColor
        layer.shadowOpacity = 0.7
        layer.shadowRadius = 6
        layer.shadowOffset = .zero
    }
    required init?(coder: NSCoder) { fatalError() }
}

private final class TapTargetRingView: UIView {
    private let ring = UIView()
    private let dot = UIView()
    private var animating = false

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        isUserInteractionEnabled = false
        let accent = PinLayerView.mapAccent

        ring.frame = CGRect(x: 6, y: 6, width: 32, height: 32)
        ring.layer.cornerRadius = 16
        ring.layer.borderWidth = 2
        ring.layer.borderColor = accent.cgColor
        ring.backgroundColor = accent.withAlphaComponent(0.18)
        addSubview(ring)

        dot.frame = CGRect(x: 17, y: 17, width: 10, height: 10)
        dot.layer.cornerRadius = 5
        dot.backgroundColor = accent
        dot.layer.borderWidth = 2
        dot.layer.borderColor = UIColor.white.cgColor
        addSubview(dot)
    }
    required init?(coder: NSCoder) { fatalError() }

    func setAnimating(_ shouldAnimate: Bool) {
        if shouldAnimate && !animating {
            animating = true
            let pulse = CABasicAnimation(keyPath: "transform.scale")
            pulse.fromValue = 0.85
            pulse.toValue = 1.45
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.9
            fade.toValue = 0.1
            let group = CAAnimationGroup()
            group.animations = [pulse, fade]
            group.duration = 1.6
            group.repeatCount = .infinity
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ring.layer.add(group, forKey: "tapPulse")
        } else if !shouldAnimate && animating {
            animating = false
            ring.layer.removeAnimation(forKey: "tapPulse")
        }
    }
}
