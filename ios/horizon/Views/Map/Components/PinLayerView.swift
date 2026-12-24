//
//  PinLayerView.swift
//  horizon
//
//  Pooled pass-through UIKit pin overlay sitting strictly ABOVE the Metal fog
//  layer (and below Apple Maps attribution) for city/fog zoom (< 38 km).
//  Renders:
//  - Subtle active Sidequest pins (multiple simultaneously!)
//  - Pulsing GPU CAAnimation Live Drop beacons
//  - Pan-invariant Mercator grid clustered completed memory pins smoothly
//    morphing from tiny 10pt visited dots (3.5+ km) into 44pt Apple Photos–
//    style rounded photo thumbnails (< 1.2 km) backed by async 140px PhotoCache
//  - Live user location dot & dim-fog tap target ring.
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

    /// Pass touches through empty areas so MapKit pan/zoom/tap gestures work seamlessly.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for subview in subviews.reversed() where !subview.isHidden && subview.isUserInteractionEnabled && subview.alpha > 0.05 {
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

        // Hide city-layer pins when handed off to native MKAnnotationView (>= 38 km).
        let visibleInFogRegime = distance < 38_000
        isHidden = !visibleInFogRegime
        guard visibleInFogRegime else { return }

        // 1. User live location dot
        if let userLocation, CLLocationCoordinate2DIsValid(userLocation) {
            let pt = map.convert(userLocation, toPointTo: self)
            playerDot.isHidden = !bounds.insetBy(dx: -30, dy: -30).contains(pt)
            if !playerDot.isHidden { playerDot.center = pt }
        } else {
            playerDot.isHidden = true
        }

        // 2. Dim-fog tap target ring (while scouting or confirming)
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

        // 3. Active Sidequest Pins (multiple simultaneously!)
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
            let pt = map.convert(pin.coordinate, toPointTo: self)
            let onScreen = bounds.insetBy(dx: -36, dy: -36).contains(pt)
            view.isHidden = !onScreen
            if onScreen {
                let isSelected = pin.id == selectedPinID
                view.center = CGPoint(x: pt.x, y: pt.y - 8)
                view.layer.zPosition = isSelected ? 40 : 20
                view.configure(selected: isSelected, label: pin.placeDisplayName)
            }
        }

        // 4. Daily Live Drop Beacons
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
            let pt = map.convert(pin.coordinate, toPointTo: self)
            let onScreen = bounds.insetBy(dx: -36, dy: -36).contains(pt)
            view.isHidden = !onScreen
            if onScreen {
                let isSelected = pin.id == selectedPinID
                view.center = pt
                view.layer.zPosition = isSelected ? 42 : 30
                view.configure(selected: isSelected, animated: !reducedMotion, label: "Live Drop: \(pin.placeDisplayName)")
            }
        }

        // 5. Completed Memory Pins — Pan-Invariant Mercator Grid Clustering + Log-Distance Dot <-> Photo Morph
        // Morph progress: 0.0 at >= 3,500m (minimalistic 10pt dot) -> 1.0 at <= 1,200m (44pt Apple Photos thumbnail)
        let morph: CGFloat = {
            if distance >= 3_500 { return 0 }
            if distance <= 1_200 { return 1 }
            let t = (log2(3_500) - log2(distance)) / (log2(3_500) - log2(1_200))
            return CGFloat(max(0, min(1, t)))
        }()

        // Cluster only when zoomed out past photo-thumbnail threshold (pan-invariant Mercator grid!).
        let visibleCompleted = completedPins.compactMap { pin -> (pin: MapPinSnapshot, point: CGPoint)? in
            let pt = map.convert(pin.coordinate, toPointTo: self)
            guard bounds.insetBy(dx: -48, dy: -48).contains(pt) else { return nil }
            return (pin, pt)
        }

        var singlePins: [(pin: MapPinSnapshot, point: CGPoint)] = []
        var clusters: [(key: String, pins: [MapPinSnapshot], centerCoord: CLLocationCoordinate2D, point: CGPoint)] = []

        if distance > 2_600 && visibleCompleted.count > 1 {
            // Quantize Mercator MKMapPoint to power-of-2 grid bucket based on altitude (zero pan flicker!).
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
            view.isHidden = false
            view.center = CGPoint(x: entry.point.x, y: entry.point.y - morph * 16)
            view.layer.zPosition = 5 + morph * 5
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

// MARK: - Subtle Active Sidequest Pin

private final class ActiveSidequestPinView: UIButton {
    private let halo = UIView()
    private let core = UIView()
    private let stem = UIView()

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        let accent = UIColor(named: "AppPrimary") ?? .systemOrange

        halo.frame = CGRect(x: 8, y: 6, width: 28, height: 28)
        halo.layer.cornerRadius = 14
        halo.backgroundColor = accent.withAlphaComponent(0.24)
        halo.isUserInteractionEnabled = false
        addSubview(halo)

        stem.frame = CGRect(x: 21, y: 27, width: 2, height: 9)
        stem.layer.cornerRadius = 1
        stem.backgroundColor = UIColor.white.withAlphaComponent(0.9)
        stem.isUserInteractionEnabled = false
        addSubview(stem)

        core.frame = CGRect(x: 14, y: 12, width: 16, height: 16)
        core.layer.cornerRadius = 8
        core.backgroundColor = accent
        core.layer.borderWidth = 2.5
        core.layer.borderColor = UIColor.white.cgColor
        core.layer.shadowColor = accent.cgColor
        core.layer.shadowOpacity = 0.85
        core.layer.shadowRadius = 7
        core.layer.shadowOffset = .zero
        core.isUserInteractionEnabled = false
        addSubview(core)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(selected: Bool, label: String) {
        accessibilityLabel = label
        let scale: CGFloat = selected ? 1.25 : 1.0
        transform = CGAffineTransform(scaleX: scale, y: scale)
    }
}

// MARK: - Pulsing Live Drop Beacon

private final class LiveDropBeaconPinView: UIButton {
    private let pulseRing = UIView()
    private let core = UIView()
    private let icon = UIImageView(image: UIImage(systemName: "sparkles"))
    private var isPulsing = false

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 48, height: 48))
        let accent = UIColor(named: "AppPrimary") ?? .systemOrange

        pulseRing.frame = CGRect(x: 6, y: 6, width: 36, height: 36)
        pulseRing.layer.cornerRadius = 18
        pulseRing.layer.borderWidth = 2.0
        pulseRing.layer.borderColor = accent.withAlphaComponent(0.8).cgColor
        pulseRing.backgroundColor = accent.withAlphaComponent(0.16)
        pulseRing.isUserInteractionEnabled = false
        addSubview(pulseRing)

        core.frame = CGRect(x: 12, y: 12, width: 24, height: 24)
        core.layer.cornerRadius = 12
        core.backgroundColor = accent
        core.layer.borderWidth = 2.0
        core.layer.borderColor = UIColor.white.cgColor
        core.layer.shadowColor = accent.cgColor
        core.layer.shadowOpacity = 0.9
        core.layer.shadowRadius = 8
        core.layer.shadowOffset = .zero
        core.isUserInteractionEnabled = false
        addSubview(core)

        icon.tintColor = .white
        icon.contentMode = .scaleAspectFit
        icon.frame = CGRect(x: 5, y: 5, width: 14, height: 14)
        core.addSubview(icon)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(selected: Bool, animated: Bool, label: String) {
        accessibilityLabel = label
        let s: CGFloat = selected ? 1.22 : 1.0
        transform = CGAffineTransform(scaleX: s, y: s)

        if animated && !isPulsing {
            isPulsing = true
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.78
            scale.toValue = 1.38
            let opacity = CABasicAnimation(keyPath: "opacity")
            opacity.fromValue = 0.85
            opacity.toValue = 0.0
            let group = CAAnimationGroup()
            group.animations = [scale, opacity]
            group.duration = 2.6
            group.repeatCount = .infinity
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            pulseRing.layer.add(group, forKey: "livePulse")
        } else if !animated && isPulsing {
            isPulsing = false
            pulseRing.layer.removeAnimation(forKey: "livePulse")
            pulseRing.alpha = 0.7
        }
    }
}

// MARK: - Apple Photos–Style Zoom-Morphing Completed Memory Pin

private final class MemoryPhotoPinView: UIButton {
    private let questID: UUID
    private let dotView = UIView()
    private let photoFrame = UIView()
    private let photoImageView = UIImageView()
    private var loadedThumb = false
    private var loadTask: Task<Void, Never>?

    init(questID: UUID) {
        self.questID = questID
        super.init(frame: CGRect(x: 0, y: 0, width: 52, height: 52))

        dotView.frame = CGRect(x: 21, y: 21, width: 10, height: 10)
        dotView.layer.cornerRadius = 5
        dotView.backgroundColor = UIColor.white
        dotView.layer.borderWidth = 1.8
        dotView.layer.borderColor = (UIColor(named: "AppPrimary") ?? .systemOrange).cgColor
        dotView.layer.shadowColor = UIColor.black.cgColor
        dotView.layer.shadowOpacity = 0.45
        dotView.layer.shadowRadius = 3
        dotView.layer.shadowOffset = CGSize(width: 0, height: 1)
        dotView.isUserInteractionEnabled = false
        addSubview(dotView)

        photoFrame.frame = CGRect(x: 4, y: 4, width: 44, height: 44)
        photoFrame.layer.cornerRadius = 11
        photoFrame.backgroundColor = UIColor(named: "AppSurface") ?? .secondarySystemBackground
        photoFrame.layer.borderWidth = 2.5
        photoFrame.layer.borderColor = UIColor.white.cgColor
        photoFrame.layer.shadowColor = UIColor.black.cgColor
        photoFrame.layer.shadowOpacity = 0.35
        photoFrame.layer.shadowRadius = 6
        photoFrame.layer.shadowOffset = CGSize(width: 0, height: 2)
        photoFrame.isUserInteractionEnabled = false
        photoFrame.alpha = 0
        addSubview(photoFrame)

        photoImageView.frame = photoFrame.bounds.insetBy(dx: 2, dy: 2)
        photoImageView.layer.cornerRadius = 8.5
        photoImageView.clipsToBounds = true
        photoImageView.contentMode = .scaleAspectFill
        photoFrame.addSubview(photoImageView)
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { loadTask?.cancel() }

    func configure(morph: CGFloat, thumbnailData: Data?, label: String) {
        accessibilityLabel = label
        dotView.alpha = max(0, 1 - morph * 1.6)
        photoFrame.alpha = morph
        let scale = 0.45 + 0.55 * morph
        photoFrame.transform = CGAffineTransform(scaleX: scale, y: scale)

        if morph > 0.05 && !loadedThumb, let data = thumbnailData {
            loadedThumb = true
            if let hit = PhotoCache.cachedImage(id: questID, maxPixelSize: 140) {
                photoImageView.image = hit
            } else {
                let id = questID
                loadTask = Task { @MainActor [weak self] in
                    let img = await PhotoCache.thumbnail(for: data, id: id, maxPixelSize: 140)
                    self?.photoImageView.image = img
                }
            }
        }
    }
}

// MARK: - Completed Memory Cluster Pill

private final class MemoryClusterPinView: UIButton {
    private let pill = UIView()
    private let countLabel = UILabel()
    private var tapHandler: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        pill.frame = CGRect(x: 7, y: 7, width: 30, height: 30)
        pill.layer.cornerRadius = 15
        pill.backgroundColor = UIColor.white.withAlphaComponent(0.94)
        pill.layer.borderWidth = 2.0
        pill.layer.borderColor = (UIColor(named: "AppPrimary") ?? .systemOrange).cgColor
        pill.layer.shadowColor = UIColor.black.cgColor
        pill.layer.shadowOpacity = 0.35
        pill.layer.shadowRadius = 5
        pill.layer.shadowOffset = CGSize(width: 0, height: 2)
        pill.isUserInteractionEnabled = false
        addSubview(pill)

        countLabel.frame = pill.bounds
        countLabel.textAlignment = .center
        countLabel.font = .systemFont(ofSize: 12, weight: .bold)
        countLabel.textColor = .black
        pill.addSubview(countLabel)

        addAction(UIAction { [weak self] _ in
            self?.tapHandler?()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(count: Int, previewQuestID: UUID?, previewData: Data?, onTap: @escaping () -> Void) {
        countLabel.text = "\(count)"
        accessibilityLabel = "\(count) visited places"
        tapHandler = onTap
    }
}

// MARK: - User Live Location Dot & Dim-Fog Tap Pulse Ring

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
        let accent = UIColor(named: "AppPrimary") ?? .systemOrange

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
