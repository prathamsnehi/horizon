//
//  MapSurface.swift
//  horizon
//
//  World-scale UIKit MKMapView host combining:
//  - Realistic satellite imagery (3D Globe)
//  - Direct GPU SDF Fog (DiscoveryLayer / Discovery.metal) with rolling MapAtlas
//  - Hybrid Pin Handoff (Option 2C): pooled PinLayerView above fog (< 38 km)
//    handing off to native clusterable MKAnnotationView (>= 38 km)
//  - RegionalOverlayManager (US States, US 4 Census Regions, World Countries + `%` pills)
//  - Dim-fog tap detection for self-discoverable "Find Sidequests here" callouts.
//

import CoreLocation
import MapKit
import SwiftUI

private final class OverviewVisitedAnnotation: NSObject, MKAnnotation {
    let questID: UUID
    let title: String?
    dynamic var coordinate: CLLocationCoordinate2D

    init(pin: MapPinSnapshot) {
        self.questID = pin.id
        self.title = pin.placeDisplayName
        self.coordinate = pin.coordinate
        super.init()
    }
}

final class MapSurface: UIView, MKMapViewDelegate, UIGestureRecognizerDelegate {
    private let model: MapScreenModel
    private var camera: MapCameraModel { model.camera }
    private let map = MKMapView()
    private let fog: FogMetalView
    private let pinLayer = PinLayerView()
    private var regionalManager: RegionalOverlayManager?

    private weak var lastWorldStore: WorldStore?
    private var overviewAnnotations: [OverviewVisitedAnnotation] = []
    private var overviewPinIDs: Set<UUID> = []
    private var showingOverviewPins = false

    private var bottomInset: CGFloat = 0
    private var reducedMotion = false
    private var applyingCamera = false
    private var usingRealisticGlobe = false
    private var flight: MapFlight?
    private var displayLink: CADisplayLink?

    init(model: MapScreenModel) {
        self.model = model
        let cam = model.camera
        fog = FogMetalView(camera: cam, onRevealComplete: { [weak model] in
            model?.finishReveal()
        })

        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = .black

        // Flat satellite imagery keeps every street, building, and coastline
        // locked strictly to z = 0 (eliminating 3D skyscraper/terrain parallax
        // drift against the GPU fog) while preserving the full 3D globe zoomed out.
        map.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
        map.backgroundColor = .black
        map.insetsLayoutMarginsFromSafeArea = false
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.delegate = self
        map.register(RegionPercentAnnotationView.self, forAnnotationViewWithReuseIdentifier: RegionPercentAnnotationView.reuseID)
        addSubview(map)

        // Keep fog above imagery/tiles and below Apple Maps attribution.
        map.insertSubview(fog, at: min(1, map.subviews.count))

        // Insert pooled PinLayerView strictly ABOVE fog and below attribution.
        pinLayer.onSelectActivePin = { [weak model] id in
            model?.onTapActivePin?(id)
        }
        pinLayer.onSelectCompletedPin = { [weak model] id in
            model?.onTapCompletedPin?(id)
        }
        pinLayer.onSelectCluster = { [weak self, weak model] coord in
            guard let self, let model else { return }
            model.zoomIntoCluster(at: coord, reducedMotion: self.reducedMotion)
        }
        map.insertSubview(pinLayer, aboveSubview: fog)

        regionalManager = RegionalOverlayManager(mapView: map)

        map.addGestureRecognizer(FlightInterruption { [weak self] in self?.cancelFlight() })

        let dimTap = UITapGestureRecognizer(target: self, action: #selector(handleMapTap(_:)))
        dimTap.delegate = self
        dimTap.cancelsTouchesInView = false
        map.addGestureRecognizer(dimTap)

        // Lazily load US & World open-data GeoJSON in background (0 ms launch cost).
        Task { [weak self] in
            await WorldAtlas.shared.ensureAllLoaded()
            guard let self, let store = self.lastWorldStore else { return }
            self.regionalManager?.updateProgress(store.regionProgress, forceRebuild: true)
            self.regionalManager?.syncCamera(pose: self.camera.pose)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(worldStore: WorldStore, bottomInset: CGFloat, reducedMotion: Bool) {
        self.lastWorldStore = worldStore
        if self.reducedMotion != reducedMotion {
            self.reducedMotion = reducedMotion
        }
        if reducedMotion, let flight {
            fly(to: flight.to, animated: false)
        }
        if abs(self.bottomInset - bottomInset) > 0.5 {
            self.bottomInset = bottomInset
            setNeedsLayout()
        }

        regionalManager?.updateProgress(worldStore.regionProgress)
        refreshGPUFog(worldStore: worldStore)
        refreshPins(worldStore: worldStore)
        regionalManager?.syncCamera(pose: camera.pose)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !bounds.isEmpty, !applyingCamera else { return }
        let top = window?.safeAreaInsets.top ?? safeAreaInsets.top
        let bottom = min(bottomInset, max(0, bounds.height - top - 1))
        let margins = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
        guard map.frame != bounds || map.layoutMargins != margins else { return }

        let pose = camera.pose
        applyingCamera = true
        map.frame = bounds
        map.layoutMargins = margins
        fog.frame = bounds
        pinLayer.frame = bounds
        apply(pose)
    }

    private func apply(_ pose: MapPose) {
        guard !bounds.isEmpty else { return }
        applyingCamera = true
        map.setCamera(
            MKMapCamera(
                lookingAtCenter: pose.center,
                fromDistance: pose.distance,
                pitch: pose.pitch,
                heading: 0
            ),
            animated: false
        )
        applyingCamera = false
        sync()
    }

    func fly(to destination: MapPose, animated: Bool) {
        cancelFlight()
        guard animated, !reducedMotion, window != nil else {
            apply(destination)
            return
        }
        flight = MapFlight(from: camera.pose, to: destination)
        let link = CADisplayLink(target: self, selector: #selector(advance(_:)))
        if let screen = window?.windowScene?.screen {
            let fps = Float(screen.maximumFramesPerSecond)
            link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, fps), maximum: fps, preferred: fps)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func advance(_ link: CADisplayLink) {
        if flight?.start == nil { flight?.start = link.timestamp }
        guard let flight, let start = flight.start else { return }
        let fraction = max(0, (link.targetTimestamp - start) / flight.duration)
        apply(flight.pose(at: fraction))
        if fraction >= 1 {
            stopFlight()
            model.handleCameraSettled()
        }
    }

    private func stopFlight() {
        displayLink?.invalidate()
        displayLink = nil
        flight = nil
    }

    private func cancelFlight() {
        stopFlight()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { cancelFlight() }
    }

    func stop() {
        cancelFlight()
        map.delegate = nil
    }

    // MARK: Dim-Fog Tap Handling

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Ignore taps on pins or interactive controls inside pinLayer.
        let loc = touch.location(in: pinLayer)
        if pinLayer.hitTest(loc, with: nil) != nil {
            return false
        }
        return true
    }

    @objc private func handleMapTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        // Only enable dim-fog tap-to-Sidequest inside street/city fog zoom (< 35 km).
        guard camera.pose.distance < 35_000 else { return }
        let point = recognizer.location(in: map)
        let coord = map.convert(point, toCoordinateFrom: map)
        guard CLLocationCoordinate2DIsValid(coord) else { return }
        model.onTapDimFog?(coord)
    }

    // MARK: MKMapViewDelegate

    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
        guard !applyingCamera, !map.bounds.isEmpty else { return }
        sync()
    }

    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        guard !applyingCamera, flight == nil else { return }
        sync()
        model.handleCameraSettled()
    }

    private func sync() {
        let c = map.camera
        guard c.centerCoordinateDistance > 0, CLLocationCoordinate2DIsValid(c.centerCoordinate) else { return }
        camera.pose = MapPose(center: c.centerCoordinate, distance: c.centerCoordinateDistance, pitch: c.pitch)

        // Use `.flat` in street/city fog range for 0.00pt zero-parallax lock,
        // and switch seamlessly to `.realistic` above 120 km for the 3D Earth globe!
        let wantGlobe = usingRealisticGlobe
            ? (c.centerCoordinateDistance >= 45_000)
            : (c.centerCoordinateDistance >= 120_000)
        if wantGlobe != usingRealisticGlobe {
            usingRealisticGlobe = wantGlobe
            map.preferredConfiguration = MKImageryMapConfiguration(
                elevationStyle: wantGlobe ? .realistic : .flat
            )
        }

        if let store = lastWorldStore {
            refreshGPUFog(worldStore: store)
            refreshPins(worldStore: store)
        }
        regionalManager?.syncCamera(pose: camera.pose)
    }

    private func refreshGPUFog(worldStore: WorldStore) {
        let opacity = camera.fogOpacity
        fog.isHidden = opacity <= 0.001
        guard !fog.isHidden else {
            fog.syncAndRenderNow()
            return
        }

        _ = camera.reanchorIfNeeded(for: camera.pose.center)
        guard let ground = GroundProjection(map: map, atlas: camera.atlas, pose: camera.pose) else { return }
        camera.projection = ground

        // Re-pack <= 128 visible pockets relative to rolling MapAtlas.origin.
        let cullRadius = max(3_500, camera.pose.distance * 1.1)
        let packed = GPUPocketPacker.pack(
            pockets: worldStore.fogPockets,
            excluding: model.revealingPocket?.id,
            in: camera.atlas,
            cameraCenterMeters: ground.meters,
            cullRadiusMeters: cullRadius
        )
        if packed != camera.gpuPocketFloats {
            camera.gpuPocketFloats = packed
        }
        // Synchronous atomic Metal render inside the exact same CA frame as MKMapView!
        fog.syncAndRenderNow()
    }

    private func refreshPins(worldStore: WorldStore) {
        let distance = camera.pose.distance
        // Option 2C Hybrid Pin Handoff:
        // < 38 km: Pooled PinLayerView above fog (120 Hz + Apple Photos morph)
        // >= 38 km: Native clusterable MKAnnotationView (exact 3D globe + far-side culling)
        pinLayer.update(
            on: map,
            distance: distance,
            activePins: worldStore.activePins,
            liveDropPins: worldStore.liveDropPins,
            completedPins: worldStore.completedPins,
            userLocation: model.userLocation,
            tappedDimCoordinate: model.tappedDimCoordinate,
            selectedPinID: model.selectedPinID,
            reducedMotion: reducedMotion
        )

        let wantOverviewPins = distance >= 38_000
        if wantOverviewPins != showingOverviewPins {
            showingOverviewPins = wantOverviewPins
            if wantOverviewPins {
                syncOverviewAnnotations(completedPins: worldStore.completedPins)
            } else if !overviewAnnotations.isEmpty {
                map.removeAnnotations(overviewAnnotations)
                overviewAnnotations.removeAll()
                overviewPinIDs.removeAll()
            }
        } else if wantOverviewPins {
            syncOverviewAnnotations(completedPins: worldStore.completedPins)
        }
    }

    private func syncOverviewAnnotations(completedPins: [MapPinSnapshot]) {
        let currentIDs = Set(completedPins.map(\.id))
        guard currentIDs != overviewPinIDs else { return }
        if !overviewAnnotations.isEmpty {
            map.removeAnnotations(overviewAnnotations)
        }
        overviewAnnotations = completedPins.map { OverviewVisitedAnnotation(pin: $0) }
        overviewPinIDs = currentIDs
        map.addAnnotations(overviewAnnotations)
    }

    // MARK: Renderers & Native Globe Annotations

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let regional = regionalManager?.renderer(for: overlay) {
            return regional
        }
        return MKOverlayRenderer(overlay: overlay)
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        if let labelAnn = annotation as? RegionLabelAnnotation {
            let view = (mapView.dequeueReusableAnnotationView(withIdentifier: RegionPercentAnnotationView.reuseID) as? RegionPercentAnnotationView)
                ?? RegionPercentAnnotationView(annotation: labelAnn, reuseIdentifier: RegionPercentAnnotationView.reuseID)
            view.annotation = labelAnn
            view.configure(name: labelAnn.name, percentage: labelAnn.percentage)
            return view
        }

        if let visited = annotation as? OverviewVisitedAnnotation {
            let reuseID = "OverviewVisitedPin"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: reuseID)
                ?? MKAnnotationView(annotation: visited, reuseIdentifier: reuseID)
            view.annotation = visited
            view.clusteringIdentifier = "horizon.visited.overview"
            view.canShowCallout = false
            view.frame = CGRect(x: 0, y: 0, width: 12, height: 12)
            view.layer.cornerRadius = 6
            view.backgroundColor = UIColor(named: "AppPrimary") ?? .systemOrange
            view.layer.borderWidth = 1.8
            view.layer.borderColor = UIColor.white.cgColor
            return view
        }

        if let cluster = annotation as? MKClusterAnnotation {
            let reuseID = "OverviewVisitedCluster"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: reuseID)
                ?? MKAnnotationView(annotation: cluster, reuseIdentifier: reuseID)
            view.annotation = cluster
            view.canShowCallout = false
            view.frame = CGRect(x: 0, y: 0, width: 24, height: 24)
            view.layer.cornerRadius = 12
            view.backgroundColor = UIColor(named: "AppPrimary") ?? .systemOrange
            view.layer.borderWidth = 2
            view.layer.borderColor = UIColor.white.cgColor
            view.subviews.forEach { $0.removeFromSuperview() }
            let lbl = UILabel(frame: view.bounds)
            lbl.text = "\(cluster.memberAnnotations.count)"
            lbl.textAlignment = .center
            lbl.font = .systemFont(ofSize: 10, weight: .bold)
            lbl.textColor = .black
            view.addSubview(lbl)
            return view
        }

        return nil
    }

    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
        mapView.deselectAnnotation(view.annotation, animated: false)
        if let cluster = view.annotation as? MKClusterAnnotation {
            model.zoomIntoCluster(at: cluster.coordinate, reducedMotion: reducedMotion)
        } else if let visited = view.annotation as? OverviewVisitedAnnotation {
            model.onTapCompletedPin?(visited.questID)
        }
    }

    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: Error) {
        guard window != nil, (error as? URLError)?.code != .cancelled else { return }
        camera.failure = "Satellite imagery couldn't load. Check your connection and try again."
    }
}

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
