import MapKit
import SwiftUI

final class MapSurface: UIView, MKMapViewDelegate {
    private let model: MapScreenModel
    private var camera: MapCameraModel { model.camera }
    private let map = MKMapView()
    private let fog: UIView
    private let imagery = FlightImagery()
    private let chicago = MKPointAnnotation()
    private var pins: [MapMarker: MapPin] = [:]
    private var highlight: MKMultiPolygon?
    private var coverage: MapCoverage?
    private var sheetInset: CGFloat = 0
    private var reducedMotion = false
    private var applyingCamera = false
    private var viewportDistance = 0.0
    private var flight: (from: MapPose, to: MapPose, start: CFTimeInterval, duration: Double)?
    private var displayLink: CADisplayLink?

    init(model: MapScreenModel) {
        self.model = model
        fog = UIHostingConfiguration {
            DiscoveryLayer(model: model)
                .overlay(alignment: .bottom) {
                    // Give the native white attribution contrast over pale clouds.
                    LinearGradient(colors: [.clear, .black.opacity(0.48)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 64)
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
        map.clipsToBounds = true
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = false
        map.delegate = self
        addSubview(map)
        chicago.coordinate = MapAtlas.origin
        chicago.title = MapMarker.overview.label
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

    func update(bottomInset: CGFloat, reducedMotion: Bool) {
        if self.reducedMotion != reducedMotion {
            self.reducedMotion = reducedMotion
            if reducedMotion { imagery.pause() }
            else if window != nil { imagery.prepare() }
        }
        if reducedMotion, let flight { fly(to: flight.to, animated: false) }
        if sheetInset != bottomInset {
            sheetInset = bottomInset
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
        guard !bounds.isEmpty else { return }
        if !applyingCamera, map.frame != viewport(for: viewportDistance) {
            apply(camera.pose)
        }
    }

    // The maximum native camera distance still crops the sides of Earth in a
    // tall portrait viewport. Give the live map a shorter viewport in space.
    private func viewport(for distance: Double) -> CGRect {
        let height = max(1, bounds.height - sheetInset + 4)
        let globeHeight = min(height, bounds.width * 1.35)
        let t = min(1, max(0, (distance - 24_000_000) / 15_000_000))
        let shrink = (height - globeHeight) * t * t * (3 - 2 * t)
        return CGRect(x: 0, y: (shrink * 0.72).rounded(), width: bounds.width, height: height - shrink.rounded())
    }

    private func apply(_ pose: MapPose) {
        guard !bounds.isEmpty else { return }
        applyingCamera = true
        viewportDistance = pose.scaleDistance
        let frame = viewport(for: viewportDistance)
        if map.frame != frame {
            map.frame = frame
            fog.frame = map.bounds
        }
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
        flight = (from, destination, CACurrentMediaTime(), from.duration(to: destination))
        let link = CADisplayLink(target: self, selector: #selector(advance(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func advance(_ link: CADisplayLink) {
        guard let flight else { return }
        let fraction = (link.targetTimestamp - flight.start) / flight.duration
        if fraction >= 1 {
            apply(flight.to)
            cancelFlight()
        } else {
            let pose = flight.from.interpolated(to: flight.to, fraction: max(0, fraction))
            apply(pose)
            if flight.from.isLongFlight(to: flight.to) ||
                (flight.from.perspective == .country && flight.to.perspective == .globe) {
                imagery.show(on: map, distance: pose.distance,
                             ascending: flight.to.distance > flight.from.distance, fraction: fraction)
            }
        }
    }

    private func cancelFlight() {
        displayLink?.invalidate()
        displayLink = nil
        flight = nil
        imagery.isHidden = true
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelFlight()
            imagery.pause()
        } else if !reducedMotion {
            imagery.prepare()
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
        if camera.canTilt { camera.setManualPitch(camera.pose.pitch) }
        // A pure spin can change camera distance by millions of meters. Leave
        // MapKit in control unless the user has actually changed zoom levels.
        let scale = camera.pose.scaleDistance
        if abs(scale - viewportDistance) > 0.02 * viewportDistance,
           abs(map.frame.height - viewport(for: scale).height) > 2 {
            viewportDistance = scale
            setNeedsLayout()
        }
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
        guard !fog.isHidden, let ground = GroundProjection(map: map) else { return }
        camera.projection = ground
        camera.footprint = ground.project(model.coverage.path)
        camera.previousFootprint = model.coverageBeforeReveal.map { ground.project($0.path) }
    }

    // Local pins share the map's coordinate conversion but sit above the fog.
    // At world scale MapKit manages visibility on the far side of Earth.
    private func updatePins() {
        guard !map.bounds.isEmpty else { return }
        let nearby = camera.fog > 0.5
        let showingOverview = map.annotations.contains(where: { $0 === chicago })
        if nearby && showingOverview { map.removeAnnotation(chicago) }
        if !nearby && !showingOverview { map.addAnnotation(chicago) }
        var wanted: Set<MapMarker> = []
        if nearby {
            for quest in model.choices.reversed() {
                let key = MapMarker.quest(quest)
                wanted.insert(key)
                let pin = place(key, at: quest.coordinate, offset: -13)
                pin.setSelected(model.selected == quest, reducedMotion: reducedMotion)
                pin.layer.zPosition = model.selected == quest ? 2 : 1
            }
            wanted.insert(.player)
            place(.player, at: MapAtlas.origin).layer.zPosition = 3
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
            pin = MapPin(marker, selected: false)
            if case .quest(let quest) = marker {
                pin.addAction(UIAction { [weak self] _ in
                    guard let self else { return }
                    self.model.select(self.model.selected == quest ? nil : quest, reducedMotion: self.reducedMotion)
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
        guard annotation === chicago else { return nil }
        let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
        let pin = MapPin(.overview, selected: false)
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
