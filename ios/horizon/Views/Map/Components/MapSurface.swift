import MapKit
import SwiftUI

final class MapSurface: UIView, MKMapViewDelegate {
    private let model: MapScreenModel
    private var onOpenQuest: () -> Void
    private var camera: MapCameraModel { model.camera }
    private let map = MKMapView()
    private let fog: UIView
    private let imagery: FlightImagery
    private let cityMarker = MKPointAnnotation()
    private var pins: [MapMarker: MapPin] = [:]
    private var highlight: MKMultiPolygon?
    private var coverage: MapCoverage?
    private var bottomInset: CGFloat = 0
    private var reducedMotion = false
    private var applyingCamera = false
    private var flight: (from: MapPose, to: MapPose, start: CFTimeInterval?, duration: Double)?
    private var displayLink: CADisplayLink?

    init(model: MapScreenModel, onOpenQuest: @escaping () -> Void) {
        self.model = model
        self.onOpenQuest = onOpenQuest
        imagery = FlightImagery(city: model.city)
        fog = UIHostingConfiguration {
            DiscoveryLayer(model: model)
                .overlay(alignment: .bottom) {
                    // Give the native white attribution contrast over pale clouds.
                    LinearGradient(colors: [.clear, .black.opacity(0.48), .black.opacity(0.48)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 96)
                }
                .ignoresSafeArea()
        }
        .margins(.all, 0)
        .makeContentView()
        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = .black
        map.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
        map.backgroundColor = .black
        map.insetsLayoutMarginsFromSafeArea = false
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.delegate = self
        addSubview(map)
        cityMarker.coordinate = model.city.atlas.origin
        cityMarker.title = "Explore \(model.city.name)"
        fog.traitOverrides.displayScale = 1
        fog.contentScaleFactor = 1
        fog.backgroundColor = .clear
        fog.isUserInteractionEnabled = false
        fog.accessibilityElementsHidden = true
        // Keep the noninteractive fog above the imagery and beneath the map controls.
        map.insertSubview(fog, at: min(1, map.subviews.count))
        map.insertSubview(imagery, belowSubview: fog)
        map.addGestureRecognizer(FlightInterruption { [weak self] in self?.cancelFlight() })
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(bottomInset: CGFloat, reducedMotion: Bool, onOpenQuest: @escaping () -> Void) {
        self.onOpenQuest = onOpenQuest
        if self.reducedMotion != reducedMotion {
            self.reducedMotion = reducedMotion
            if reducedMotion { imagery.pause() }
            else { prepareImagery() }
        }
        if reducedMotion, let flight { fly(to: flight.to, animated: false) }
        if self.bottomInset != bottomInset {
            self.bottomInset = bottomInset
            setNeedsLayout()
        }
        if coverage !== model.coverage {
            coverage = model.coverage
            refreshFog()
            refreshHighlight()
        }
        updatePins()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !bounds.isEmpty, !applyingCamera else { return }
        // MapKit owns every pixel behind the tab bar. Only the camera's focus
        // and the Maps attribution need insets.
        let top = window?.safeAreaInsets.top ?? safeAreaInsets.top
        let bottom = min(bottomInset, max(0, bounds.height - top - 1))
        let margins = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
        guard map.frame != bounds || map.layoutMargins != margins else { return }
        let pose = camera.pose
        applyingCamera = true
        map.frame = bounds
        map.layoutMargins = margins
        fog.frame = bounds
        apply(pose)
        prepareImagery()
    }

    private func prepareImagery() {
        guard !reducedMotion, window != nil else { return }
        imagery.prepare(on: map)
    }

    private func apply(_ pose: MapPose) {
        guard !bounds.isEmpty else { return }
        applyingCamera = true
        map.setCamera(MKMapCamera(lookingAtCenter: pose.center, fromDistance: pose.distance,
                                  pitch: pose.pitch, heading: 0), animated: false)
        applyingCamera = false
        sync()
    }

    func fly(to destination: MapPose, animated: Bool) {
        cancelFlight()
        guard animated, !reducedMotion, window != nil else {
            apply(destination)
            return
        }
        let from = camera.pose
        flight = (from, destination, nil, from.duration(to: destination))
        let link = CADisplayLink(target: self, selector: #selector(advance(_:)))
        if let screen = window?.windowScene?.screen {
            let fps = Float(screen.maximumFramesPerSecond)
            link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, fps), maximum: fps, preferred: fps)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func advance(_ link: CADisplayLink) {
        // Start on the first display refresh, even when the map was idle.
        if flight?.start == nil { flight?.start = link.timestamp }
        guard let flight, let start = flight.start else { return }
        let fraction = max(0, (link.targetTimestamp - start) / flight.duration)
        let pose = fraction >= 1 ? flight.to : flight.from.interpolated(to: flight.to, fraction: fraction)
        apply(pose)
        if flight.from.isLongFlight(to: flight.to) {
            imagery.show(on: map, annotation: cityMarker, distance: pose.distance,
                         from: flight.from, destination: flight.to, fraction: fraction)
        }
        if fraction >= 1 {
            stopFlight()
            imagery.finish()
        }
    }

    private func stopFlight() {
        displayLink?.invalidate()
        displayLink = nil
        flight = nil
    }

    private func cancelFlight() {
        stopFlight()
        imagery.hide()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelFlight()
            imagery.pause()
        } else {
            prepareImagery()
        }
    }

    func stop() {
        cancelFlight()
        map.delegate = nil
    }

    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
        guard !applyingCamera, !map.bounds.isEmpty else { return }
        sync()
    }

    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        guard !applyingCamera, flight == nil else { return }
        sync()
    }

    private func sync() {
        let c = map.camera
        guard c.centerCoordinateDistance > 0, CLLocationCoordinate2DIsValid(c.centerCoordinate) else { return }
        let previousFog = camera.fog
        camera.pose = MapPose(center: c.centerCoordinate, distance: c.centerCoordinateDistance, pitch: c.pitch)
        if camera.fog > 0 || previousFog > 0 {
            refreshFog()
            updatePins()
        }
        if previousFog != camera.fog { refreshHighlight() }
    }

    private func refreshHighlight() {
        let opacity = 1 - camera.fog
        let overlay = opacity > 0 ? model.coverage.overlay : nil
        if overlay !== highlight {
            if let highlight { map.removeOverlay(highlight) }
            highlight = overlay
            if let overlay { map.addOverlay(overlay) }
        }
        if let overlay { map.renderer(for: overlay)?.alpha = opacity }
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        let renderer = MKMultiPolygonRenderer(overlay: overlay)
        renderer.fillColor = UIColor.appPrimary.withAlphaComponent(0.6)
        renderer.alpha = 1 - camera.fog
        return renderer
    }

    private func refreshFog() {
        fog.isHidden = camera.fog == 0
        fog.alpha = camera.fog
        guard !fog.isHidden, let ground = GroundProjection(map: map, atlas: model.city.atlas) else { return }
        camera.projection = ground
        camera.footprint = ground.project(model.coverage.path)
        camera.previousFootprint = model.coverageBeforeReveal.map { ground.project($0.path) }
    }

    // Local pins share the map's coordinate conversion but sit above the fog.
    // At world scale MapKit manages visibility on the far side of Earth.
    private func updatePins() {
        guard !map.bounds.isEmpty else { return }
        let nearby = camera.fog > 0.5
        let showingOverview = map.annotations.contains(where: { $0 === cityMarker })
        if nearby && showingOverview { map.removeAnnotation(cityMarker) }
        if !nearby && !showingOverview { map.addAnnotation(cityMarker) }
        var wanted: Set<MapMarker> = []
        if nearby {
            if let active = model.active {
                let key = MapMarker.quest(active)
                wanted.insert(key)
                let pin = place(key, at: active.coordinate, offset: -13)
                pin.setSelected(true, reducedMotion: reducedMotion)
                pin.layer.zPosition = 2
            }
            wanted.insert(.player)
            place(.player, at: model.city.atlas.origin).layer.zPosition = 3
        }
        for key in Array(pins.keys) where !wanted.contains(key) {
            pins.removeValue(forKey: key)?.removeFromSuperview()
        }
    }

    private func place(_ marker: MapMarker, at coordinate: CLLocationCoordinate2D, offset: CGFloat = 0) -> MapPin {
        let pin: MapPin
        if let existing = pins[marker] {
            pin = existing
        } else {
            let isQuest: Bool
            if case .quest = marker { isQuest = true } else { isQuest = false }
            pin = MapPin(marker, selected: isQuest)
            if isQuest {
                pin.addAction(UIAction { [weak self] _ in
                    self?.onOpenQuest()
                }, for: .touchUpInside)
            }
            pins[marker] = pin
            map.addSubview(pin)
        }
        let point = map.convert(coordinate, toPointTo: map)
        pin.isHidden = !map.bounds.contains(point)
        if !pin.isHidden { pin.center = CGPoint(x: point.x, y: point.y + offset) }
        return pin
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        guard annotation === cityMarker else { return nil }
        let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
        let pin = MapPin(.overview, selected: false)
        pin.accessibilityLabel = cityMarker.title
        view.bounds = pin.bounds
        view.displayPriority = .required
        view.addSubview(pin)
        pin.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.model.navigate(.nearby, reducedMotion: self.reducedMotion)
        }, for: .touchUpInside)
        return view
    }

    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: Error) {
        guard window != nil, (error as? URLError)?.code != .cancelled else { return }
        camera.failure = "Satellite imagery couldn’t load. Check your connection and try again."
    }
}

// Yield immediately so all of MapKit's own gestures still receive the touch.
private final class FlightInterruption: UIGestureRecognizer {
    private let cancel: () -> Void

    init(cancel: @escaping () -> Void) {
        self.cancel = cancel
        super.init(target: nil, action: nil)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        cancel()
        state = .failed
    }
}
