import MapKit

// A fast flight crosses more tile levels than MapKit can load in a second.
// Register a small set of in-memory satellite snapshots to the live projection.
// They never block a flight or receive gestures. MapKit still owns the camera.
final class FlightImagery: UIView {
    private enum Framing {
        case region(Double)
        case overview(MapPose)
    }

    private struct Level {
        let image: UIImageView
        let anchor: CGPoint
        let pointsPerMeter: CGFloat
        let perspective: MapPerspective?
    }

    private let city: MapCity
    private let east: CLLocationCoordinate2D
    private let marker = MapPin(.overview, selected: false)
    private var levels: [Level] = []
    private var loading: Task<Void, Never>?

    init(city: MapCity) {
        self.city = city
        east = city.atlas.coordinate(CGPoint(x: 1_000, y: 0))
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        isHidden = true
        addSubview(marker)
    }

    required init?(coder: NSCoder) { fatalError() }

    func prepare() {
        let spans: [Double] = [2_300, 8_000, 32_000, 128_000, 512_000, 2_048_000, 7_000_000, 16_384_000]
        let frames = spans.map(Framing.region) + [.overview(city.countryPose), .overview(city.globePose)]
        guard loading == nil, levels.count < frames.count else { return }
        let remaining = frames.dropFirst(levels.count)
        loading = Task { [weak self, city, east] in
            for framing in remaining {
                guard !Task.isCancelled else { return }
                let options = MKMapSnapshotter.Options()
                options.traitCollection = UITraitCollection(displayScale: 1)
                let perspective: MapPerspective?
                switch framing {
                case .overview(let pose):
                    perspective = pose.perspective
                    options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
                    options.size = CGSize(width: 840, height: 720)
                    options.camera = MKMapCamera(lookingAtCenter: pose.center, fromDistance: pose.distance,
                                                 pitch: 0, heading: 0)
                case .region(let span):
                    perspective = nil
                    options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
                    options.size = CGSize(width: 480, height: 640)
                    let origin = MKMapPoint(city.atlas.origin)
                    let height = span / MKMetersPerMapPointAtLatitude(city.atlas.origin.latitude)
                    options.mapRect = MKMapRect(x: origin.x - height * 0.375, y: origin.y - height / 2,
                                                width: height * 0.75, height: height)
                }
                guard let shot = try? await MKMapSnapshotter(options: options).start(),
                      !Task.isCancelled, let self else { return }
                let anchor = shot.point(for: city.atlas.origin)
                let density = (shot.point(for: east).x - anchor.x) / 1_000
                guard density > 0, density.isFinite else { return }
                let view = UIImageView(image: shot.image)
                view.isHidden = true
                self.insertSubview(view, at: 0)
                self.levels.append(Level(image: view, anchor: anchor, pointsPerMeter: density,
                                         perspective: perspective))
            }
        }
    }

    func pause() {
        loading?.cancel()
        loading = nil
    }

    // MapKit can still be drawing the last tile level when the camera stops.
    // Leave the aligned image in place briefly without prolonging the flight.
    func finish() {
        guard !isHidden else { return }
        UIView.animate(withDuration: 0.18, delay: 0.16, options: [.allowUserInteraction]) {
            self.alpha = 0
        }
    }

    func hide() {
        layer.removeAllAnimations()
        isHidden = true
    }

    func show(on map: MKMapView, distance: Double, from: MapPose, destination: MapPose, fraction: Double) {
        // Descents can start over another continent. Keep the live globe
        // visible until the city is back in view.
        let ascending = destination.distance > from.distance
        let local = ascending ? log2(distance / 3_000) : (distance - city.nearbyPose.distance) / 370
        let distant = ascending ? 1 : (12_000_000 - distance) / 6_000_000
        alpha = max(0, min(1, local, distant, fraction / 0.32))
        isHidden = alpha == 0 || levels.isEmpty
        guard !isHidden else { return }
        frame = map.bounds
        let center = map.convert(city.atlas.origin, toPointTo: map)
        let density = (map.convert(east, toPointTo: map).x - center.x) / 1_000
        guard density > 0, density.isFinite, bounds.contains(center) else { isHidden = true; return }
        marker.center = center
        marker.isHidden = distance < 20_000
        let height = max(2 * max(center.y, bounds.height - center.y),
                         2 * max(center.x, bounds.width - center.x) / 0.75)
        // A globe image scaled around the city cannot reproduce the horizon
        // at Country altitude. Use the same camera as the live endpoint.
        let framing = ascending ? destination.perspective : from.perspective
        // Leave the regional images before the destination, even when the
        // country fits in a single metropolitan area.
        let handoff = min(14_000_000, framing == .country ? city.countryDistance : city.globePose.distance)
        var covered = false
        var visible = false
        for level in levels {
            let view = level.image
            let scale = density / level.pointsPerMeter
            let ratio = view.bounds.height * scale / height
            let matches = level.perspective.map { $0 == framing } ?? (ratio > 1)
            view.isHidden = covered || !matches
            if view.isHidden { continue }
            let offset = CGPoint(x: (view.bounds.midX - level.anchor.x) * scale,
                                 y: (view.bounds.midY - level.anchor.y) * scale)
            view.center = CGPoint(x: center.x + offset.x, y: center.y + offset.y)
            // At the Globe preset a local meter scale underestimates the
            // rendered limb by 4%. Match the disc about its center, keeping
            // the marker on MapKit's own projection.
            let imageScale = level.perspective == .globe ? scale * 1.04 : scale
            view.transform = CGAffineTransform(scaleX: imageScale, y: imageScale)
            view.alpha = level.perspective == nil
                ? max(0, min(1, (ratio - 1) * 2, (handoff - distance) / (handoff * 0.42)))
                : 1
            visible = visible || view.alpha > 0
            covered = view.alpha == 1
        }
        isHidden = !visible
    }
}
