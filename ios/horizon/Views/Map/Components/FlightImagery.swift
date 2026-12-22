import MapKit

// A fast flight crosses more tile levels than MapKit can load in a second.
// Register a small set of in-memory satellite snapshots to the live projection.
// They never block a flight or receive gestures. MapKit still owns the camera.
final class FlightImagery: UIView {
    private struct Level {
        let image: UIImageView
        let anchor: CGPoint
        let pointsPerMeter: CGFloat
        let globe: Bool
    }

    private static let east = MapAtlas.coordinate(CGPoint(x: 1_000, y: 0))
    private let marker = MapPin(.overview, selected: false)
    private var levels: [Level] = []
    private var loading: Task<Void, Never>?

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        isHidden = true
        clipsToBounds = true
        addSubview(marker)
    }

    required init?(coder: NSCoder) { fatalError() }

    func prepare() {
        let spans: [Double?] = [2_300, 8_000, 32_000, 128_000, 512_000, 2_048_000, 7_000_000, 16_384_000, nil]
        guard loading == nil, levels.count < spans.count else { return }
        let remaining = spans.dropFirst(levels.count)
        loading = Task { [weak self] in
            for span in remaining {
                guard !Task.isCancelled else { return }
                let options = MKMapSnapshotter.Options()
                options.traitCollection = UITraitCollection(displayScale: 1)
                if let span {
                    options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
                    options.size = CGSize(width: 480, height: 640)
                    let origin = MKMapPoint(MapAtlas.origin)
                    let height = span / MKMetersPerMapPointAtLatitude(MapAtlas.origin.latitude)
                    options.mapRect = MKMapRect(x: origin.x - height * 0.375, y: origin.y - height / 2,
                                                width: height * 0.75, height: height)
                } else {
                    options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
                    options.size = CGSize(width: 840, height: 720)
                    options.camera = MKMapCamera(lookingAtCenter: MapPose.globe.center,
                                                 fromDistance: MapPose.globe.distance, pitch: 0, heading: 0)
                }
                guard let shot = try? await MKMapSnapshotter(options: options).start(),
                      !Task.isCancelled, let self else { return }
                let anchor = shot.point(for: MapAtlas.origin)
                let density = (shot.point(for: Self.east).x - anchor.x) / 1_000
                guard density > 0, density.isFinite else { return }
                let view = UIImageView(image: shot.image)
                view.isHidden = true
                self.insertSubview(view, at: 0)
                self.levels.append(Level(image: view, anchor: anchor, pointsPerMeter: density, globe: span == nil))
            }
        }
    }

    func pause() {
        loading?.cancel()
        loading = nil
    }

    func show(on map: MKMapView, distance: Double, ascending: Bool, fraction: Double) {
        // Fade back to live imagery at both ends. During a descent the globe
        // is already rendered and may be facing an entirely different continent.
        let local = ascending ? log2(distance / 3_000) : (distance - MapPose().distance) / 370
        let distant = ascending ? (1 - fraction) / 0.04 : (12_000_000 - distance) / 6_000_000
        alpha = max(0, min(1, local, distant, fraction / 0.32))
        isHidden = alpha == 0 || levels.isEmpty
        guard !isHidden else { return }
        frame = map.bounds
        let center = map.convert(MapAtlas.origin, toPointTo: map)
        let density = (map.convert(Self.east, toPointTo: map).x - center.x) / 1_000
        guard density > 0, density.isFinite, bounds.contains(center) else { isHidden = true; return }
        marker.center = center
        marker.isHidden = distance < 20_000
        let height = max(2 * max(center.y, bounds.height - center.y),
                         2 * max(center.x, bounds.width - center.x) / 0.75)
        var covered = false
        var visible = false
        for level in levels {
            let view = level.image
            let scale = density / level.pointsPerMeter
            let ratio = view.bounds.height * scale / height
            view.isHidden = covered || (!level.globe && ratio <= 1)
            if view.isHidden { continue }
            view.center = CGPoint(x: center.x + (view.bounds.midX - level.anchor.x) * scale,
                                  y: center.y + (view.bounds.midY - level.anchor.y) * scale)
            view.transform = CGAffineTransform(scaleX: scale, y: scale)
            view.alpha = level.globe ? 1 : max(0, min(1, (ratio - 1) * 2, (14_000_000 - distance) / 6_000_000))
            visible = visible || view.alpha > 0
            covered = view.alpha == 1
        }
        isHidden = !visible
    }
}
