import MapKit
import SwiftUI

final class MapSurface: UIView, MKMapViewDelegate {
    private let model: MapScreenModel
    private var camera: MapCameraModel { model.camera }
    private let map = EarthMapView()
    private let fog: UIView
    private let imagery: FlightImagery
    private let cityMarker = MKPointAnnotation()
    private var pins: [MapMarker: MapPin] = [:]
    private var highlight: MKMultiPolygon?
    private var coverage: MapCoverage?
    private var sheetInset: CGFloat = 0
    private var reducedMotion = false
    private var applyingCamera = false
    private var viewportDistance = 0.0
    private var flight: (from: MapPose, to: MapPose, start: CFTimeInterval?, duration: Double)?
    private var displayLink: CADisplayLink?

    init(model: MapScreenModel) {
        self.model = model
        imagery = FlightImagery(city: model.city)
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
        contentMode = .redraw
        backgroundColor = .black
        map.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
        map.backgroundColor = .black
        // Let flight imagery extend into the sky until the curved horizon clears it.
        map.clipsToBounds = false
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = false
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

    // Continue MapKit's sky under the header without enlarging the planet.
    // The backing is static and only drawn when the surface needs display.
    override func draw(_ rect: CGRect) {
        UIColor.black.setFill()
        UIRectFill(rect)
        var seed: UInt32 = 90210
        func unit() -> CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat(seed) / CGFloat(UInt32.max)
        }
        for _ in 0..<84 {
            let x = unit() * bounds.width, y = unit() * bounds.height * 0.35
            let radius = 0.2 + unit() * 0.4
            UIColor.white.withAlphaComponent(0.15 + unit() * 0.5).setFill()
            UIBezierPath(ovalIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)).fill()
        }
    }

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

    // Give both overview cameras the same drawing surface. Resizing the
    // native renderer on each zoom step makes MapKit skip or repeat frames.
    private func viewport(for distance: Double) -> CGRect {
        let height = max(1, bounds.height - sheetInset + 4)
        let top = min(safeAreaInsets.top, height - 1)
        let overviewHeight = min(height - top, bounds.width * 1.42)
        // Leave the full map behind the title on closer country views.
        let t = min(1, max(0, (distance - 17_000_000) / 8_250_000))
        let progress = t * t * (3 - 2 * t)
        let inset = ((height - overviewHeight) * progress).rounded()
        return CGRect(x: 0, y: inset, width: bounds.width, height: height - inset)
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
            imagery.show(on: map, distance: pose.distance, from: flight.from, destination: flight.to, fraction: fraction)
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
            for quest in model.choices.reversed() {
                let key = MapMarker.quest(quest)
                wanted.insert(key)
                let pin = place(key, at: quest.coordinate, offset: -13)
                pin.setSelected(model.selected == quest, reducedMotion: reducedMotion)
                pin.layer.zPosition = model.selected == quest ? 2 : 1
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

// Keep drags and pinches above the globe on MapKit's gesture recognizers.
private final class EarthMapView: MKMapView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // Hit the map content at the top edge. UIKit still delivers gestures
        // with their original coordinates and velocity.
        let location = CGPoint(x: point.x, y: max(point.y, bounds.minY + 1))
        return super.hitTest(location, with: event)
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
