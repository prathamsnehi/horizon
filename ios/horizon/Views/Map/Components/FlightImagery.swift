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
    private var overviewOffset: CGFloat?
    private var pendingLayout: Task<Void, Never>?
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

    func prepare(on map: MKMapView) {
        guard !map.bounds.isEmpty else { return }
        let margins = map.layoutMargins
        let height = map.bounds.height
        let offset = (margins.bottom - margins.top) / (2 * height)
        pendingLayout?.cancel()
        if overviewOffset == nil || overviewOffset == offset {
            load(offset: offset, height: height)
        } else {
            // Keep the cached landing through transient sheet positions.
            pendingLayout = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                if !Task.isCancelled { self?.load(offset: offset, height: height) }
            }
        }
    }

    private func load(offset: CGFloat, height: CGFloat) {
        if overviewOffset != offset {
            loading?.cancel()
            loading = nil
            overviewOffset = offset
            levels.removeAll { level in
                guard level.perspective != nil else { return false }
                level.image.removeFromSuperview()
                return true
            }
        }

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
                    // Match the live vertical resolution with room for lateral travel.
                    options.size = CGSize(width: ceil(height * 0.75), height: height)
                    options.camera = Self.overviewCamera(pose, offset: offset)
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

    // MapKit aims at the center of the inset map. Snapshotter aims at the
    // image center. Match the ground under that pixel before rendering the
    // curved horizon. Translating a centered image would move the whole Earth.
    private static func overviewCamera(_ pose: MapPose, offset: CGFloat) -> MKMapCamera {
        // At zero pitch MapKit's vertical field of view is about 30 degrees.
        let height = 2 * pose.distance * tan(Double.pi / 12)
        var center = MKMapPoint(pose.center)
        center.y += offset * height / MKMetersPerMapPointAtLatitude(pose.center.latitude)
        let distance = pose.scaleDistance * cos(center.coordinate.latitude * .pi / 180)
        return MKMapCamera(lookingAtCenter: center.coordinate, fromDistance: distance, pitch: 0, heading: 0)
    }

    func pause() {
        pendingLayout?.cancel()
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

    func show(on map: MKMapView, annotation: MKPointAnnotation, distance: Double,
              from: MapPose, destination: MapPose, fraction: Double) {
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
        guard density > 0, density.isFinite, center.x.isFinite, center.y.isFinite,
              ascending || bounds.contains(center) else { isHidden = true; return }
        marker.isHidden = distance < 20_000
        if !marker.isHidden {
            // The native annotation follows the curved surface, while
            // convert(_:toPointTo:) projects onto the flat map at this zoom.
            if let pin = map.view(for: annotation) {
                marker.center = pin.convert(CGPoint(x: pin.bounds.midX, y: pin.bounds.midY), to: self)
            } else {
                marker.center = center
            }
        }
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
            view.transform = CGAffineTransform(scaleX: scale, y: scale)
            // On the way out a coastal city can leave the screen for a few
            // frames while its satellite image still covers the entire map.
            if !bounds.contains(center), !view.frame.contains(bounds) {
                view.isHidden = true
                continue
            }
            view.alpha = level.perspective == nil
                ? max(0, min(1, (ratio - 1) * 2, (handoff - distance) / (handoff * 0.42)))
                : 1
            visible = visible || view.alpha > 0
            covered = view.alpha == 1
        }
        isHidden = !visible
    }
}
