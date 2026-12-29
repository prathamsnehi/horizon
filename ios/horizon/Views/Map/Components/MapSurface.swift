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
    let title: String?
    dynamic var coordinate: CLLocationCoordinate2D

    init(pin: MapPinSnapshot) {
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
    private var urbanOverlay: MKMultiPolygon?
    private var urbanID: String?
    private var urbanCutouts: [CityArea] = []
    private var regionalManager: RegionalOverlayManager?

    private weak var lastWorldStore: WorldStore?
    private var overviewAnnotations: [OverviewVisitedAnnotation] = []
    private var overviewPinIDs: Set<UUID> = []
    private var showingOverviewPins = false

    private var bottomInset: CGFloat = 0
    private var reducedMotion = false
    private var applyingCamera = false
    private var flight: MapFlight?
    private var displayLink: CADisplayLink?

    // Custom 2-finger pinch state (replaces MKMapView's built-in zoom so pitch
    // tracks MapPose.preferredPitch smoothly at 120 Hz with zero VectorKit cliff
    // and zero setCamera-vs-gesture conflict).
    private var lastPinchPoint: CGPoint?
    private var lastPinchTime: CFTimeInterval = 0
    private var smoothedLogZoomVelocity: Double = 0
    private var momentumVelocity: Double = 0
    private var momentumLastTimestamp: CFTimeInterval = 0
    private var momentumLink: CADisplayLink?
    private var dimTapRecognizer: UITapGestureRecognizer?
    private var oneFingerZoomRecognizer: UILongPressGestureRecognizer?
    private var pinchRecognizer: UIPinchGestureRecognizer?
    private var oneFingerZoomOriginY: CGFloat = 0
    private var oneFingerZoomStartDist: Double = 0
    private var oneFingerZoomDidDrag = false
    private var oneFingerZoomTapPoint: CGPoint = .zero

    init(model: MapScreenModel) {
        self.model = model
        let cam = model.camera
        fog = FogMetalView(camera: cam, onRevealComplete: { [weak model] in
            model?.finishReveal()
        })

        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = .black

        // Always use 3D realistic satellite elevation (3D city buildings + 3D globe).
        // Keep 1-finger scroll/inertia 100% native; handle zoom gestures ourselves so
        // pitch glides continuously along MapPose.preferredPitch with zero VectorKit conflict.
        map.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
        map.backgroundColor = .black
        map.insetsLayoutMarginsFromSafeArea = false
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.isZoomEnabled = false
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

        map.addGestureRecognizer(FlightInterruption { [weak self] in
            self?.cancelCameraAnimations()
        })

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        map.addGestureRecognizer(pinch)
        pinchRecognizer = pinch

        // Handles both 1-finger double-tap (2x zoom in) and Apple Maps 1-handed
        // double-tap-and-drag (drag down = zoom in, drag up = zoom out).
        let oneFingerZoom = UILongPressGestureRecognizer(target: self, action: #selector(handleOneFingerZoom(_:)))
        oneFingerZoom.numberOfTapsRequired = 1
        oneFingerZoom.numberOfTouchesRequired = 1
        oneFingerZoom.minimumPressDuration = 0.0
        oneFingerZoom.allowableMovement = .greatestFiniteMagnitude
        oneFingerZoom.delegate = self
        map.addGestureRecognizer(oneFingerZoom)
        oneFingerZoomRecognizer = oneFingerZoom

        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap(_:)))
        twoFingerTap.numberOfTapsRequired = 1
        twoFingerTap.numberOfTouchesRequired = 2
        map.addGestureRecognizer(twoFingerTap)

        let dimTap = UITapGestureRecognizer(target: self, action: #selector(handleMapTap(_:)))
        dimTap.delegate = self
        dimTap.cancelsTouchesInView = false
        dimTap.require(toFail: oneFingerZoom)
        map.addGestureRecognizer(dimTap)
        dimTapRecognizer = dimTap

        // Lazily load US & World open-data GeoJSON in background (0 ms launch cost).
        Task { [weak self] in
            await WorldAtlas.shared.ensureAllLoaded()
            guard let self, let store = self.lastWorldStore else { return }
            self.regionalManager?.updateProgress(store.regionProgress, forceRebuild: true)
            self.regionalManager?.syncCamera(pose: self.camera.pose, obstacleRects: self.overviewObstacleRects())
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
        regionalManager?.syncCamera(pose: camera.pose, obstacleRects: overviewObstacleRects())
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
        cancelCameraAnimations()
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

    private func stopMomentum() {
        momentumLink?.invalidate()
        momentumLink = nil
        momentumVelocity = 0
        momentumLastTimestamp = 0
    }

    private func cancelCameraAnimations() {
        // A new gesture or flight supersedes a Local tap still waiting on GPS.
        model.awaitingLocalFix = false
        stopFlight()
        stopMomentum()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelCameraAnimations()
            map.isScrollEnabled = true
        }
    }

    func stop() {
        cancelCameraAnimations()
        map.isScrollEnabled = true
        map.delegate = nil
    }

    // MARK: Custom Smooth Zoom & Dim-Fog Gestures

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Ignore single/double taps on pins or interactive controls inside pinLayer;
        // 2-finger pinch always works anywhere over the map.
        if gestureRecognizer === dimTapRecognizer || gestureRecognizer === oneFingerZoomRecognizer {
            let loc = touch.location(in: pinLayer)
            if pinLayer.hitTest(loc, with: nil) != nil {
                return false
            }
        }
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        // Allow our custom pinch & 1-finger zoom to break in even if MKMapView's
        // internal pan briefly began first; .began then disables isScrollEnabled cleanly.
        gestureRecognizer === pinchRecognizer
            || otherGestureRecognizer === pinchRecognizer
            || gestureRecognizer === oneFingerZoomRecognizer
            || otherGestureRecognizer === oneFingerZoomRecognizer
    }

    private func maxZoomDistance(forLatitude latitude: Double) -> Double {
        36_000_000.0 * max(0.35, cos(latitude * .pi / 180))
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            cancelCameraAnimations()
            map.isScrollEnabled = false
            lastPinchPoint = gesture.numberOfTouches >= 2 ? gesture.location(in: map) : nil
            lastPinchTime = CACurrentMediaTime()
            smoothedLogZoomVelocity = 0
            gesture.scale = 1.0

        case .changed:
            guard gesture.numberOfTouches >= 2 else {
                lastPinchPoint = nil
                gesture.scale = 1.0
                return
            }
            let rawScale = Double(gesture.scale)
            gesture.scale = 1.0
            guard rawScale.isFinite, rawScale > 0.2, rawScale < 5.0 else { return }

            let c = map.camera
            let prevDist = c.centerCoordinateDistance
            guard prevDist > 0, CLLocationCoordinate2DIsValid(c.centerCoordinate) else { return }

            let maxDist = maxZoomDistance(forLatitude: c.centerCoordinate.latitude)
            let newDist = max(250.0, min(maxDist, prevDist / rawScale))
            let newPitch = MapPose.preferredPitch(forDistance: newDist, latitude: c.centerCoordinate.latitude)
            let curFinger = gesture.location(in: map)

            // Anchor-point locking below globe altitude keeps the exact street under
            // the user's two fingers pinned while zooming, panning, and tilting smoothly.
            if newDist < 3_500_000, let prevFinger = lastPinchPoint {
                let anchorCoord = map.convert(prevFinger, toCoordinateFrom: map)
                let roundTrip = map.convert(anchorCoord, toPointTo: map)
                let validAnchor = CLLocationCoordinate2DIsValid(anchorCoord)
                    && hypot(roundTrip.x - prevFinger.x, roundTrip.y - prevFinger.y) < 30

                applyingCamera = true
                map.setCamera(
                    MKMapCamera(
                        lookingAtCenter: c.centerCoordinate,
                        fromDistance: newDist,
                        pitch: newPitch,
                        heading: 0
                    ),
                    animated: false
                )

                if validAnchor {
                    let movedPt = map.convert(anchorCoord, toPointTo: map)
                    let dx = movedPt.x - curFinger.x
                    let dy = movedPt.y - curFinger.y
                    let maxShift = min(bounds.width, bounds.height) * 0.35
                    if dx.isFinite, dy.isFinite, hypot(dx, dy) > 0.25, hypot(dx, dy) < maxShift {
                        let centerPt = map.convert(c.centerCoordinate, toPointTo: map)
                        let shifted = map.convert(CGPoint(x: centerPt.x + dx, y: centerPt.y + dy), toCoordinateFrom: map)
                        if CLLocationCoordinate2DIsValid(shifted) {
                            let clampedLat = max(-85.0, min(85.0, shifted.latitude))
                            let finalCenter = CLLocationCoordinate2D(latitude: clampedLat, longitude: shifted.longitude)
                            let finalPitch = MapPose.preferredPitch(forDistance: newDist, latitude: clampedLat)
                            map.setCamera(
                                MKMapCamera(
                                    lookingAtCenter: finalCenter,
                                    fromDistance: newDist,
                                    pitch: finalPitch,
                                    heading: 0
                                ),
                                animated: false
                            )
                        }
                    }
                }
                applyingCamera = false
                sync()
            } else {
                apply(MapPose(center: c.centerCoordinate, distance: newDist, pitch: newPitch))
            }

            let now = CACurrentMediaTime()
            let dt = now - lastPinchTime
            if dt > 0.004 && dt < 0.12 {
                let instVel = log2(newDist / prevDist) / dt
                smoothedLogZoomVelocity = smoothedLogZoomVelocity * 0.6 + instVel * 0.4
            } else if dt >= 0.12 {
                smoothedLogZoomVelocity = 0
            }
            lastPinchTime = now
            lastPinchPoint = curFinger

        case .ended:
            map.isScrollEnabled = true
            lastPinchPoint = nil
            let age = CACurrentMediaTime() - lastPinchTime
            if !reducedMotion, age < 0.08, abs(smoothedLogZoomVelocity) > 0.35 {
                startPinchMomentum(velocity: max(-6.0, min(6.0, smoothedLogZoomVelocity)))
            } else {
                model.handleCameraSettled()
            }

        case .cancelled, .failed:
            map.isScrollEnabled = true
            lastPinchPoint = nil
            model.handleCameraSettled()

        default:
            break
        }
    }

    private func startPinchMomentum(velocity: Double) {
        stopMomentum()
        momentumVelocity = velocity
        momentumLastTimestamp = 0
        let link = CADisplayLink(target: self, selector: #selector(advanceMomentum(_:)))
        if let screen = window?.windowScene?.screen {
            let fps = Float(screen.maximumFramesPerSecond)
            link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, fps), maximum: fps, preferred: fps)
        }
        link.add(to: .main, forMode: .common)
        momentumLink = link
    }

    @objc private func advanceMomentum(_ link: CADisplayLink) {
        if momentumLastTimestamp == 0 {
            momentumLastTimestamp = link.timestamp
            return
        }
        let dt = max(0.001, min(0.05, link.timestamp - momentumLastTimestamp))
        momentumLastTimestamp = link.timestamp

        let c = map.camera
        guard c.centerCoordinateDistance > 0, CLLocationCoordinate2DIsValid(c.centerCoordinate) else {
            stopMomentum()
            return
        }
        let maxDist = maxZoomDistance(forLatitude: c.centerCoordinate.latitude)
        let nextDist = max(250.0, min(maxDist, c.centerCoordinateDistance * exp2(momentumVelocity * dt)))
        let nextPitch = MapPose.preferredPitch(forDistance: nextDist, latitude: c.centerCoordinate.latitude)
        apply(MapPose(center: c.centerCoordinate, distance: nextDist, pitch: nextPitch))

        momentumVelocity *= exp(-7.5 * dt)
        if abs(momentumVelocity) < 0.06 || nextDist <= 250.5 || nextDist >= maxDist - 1 {
            stopMomentum()
            model.handleCameraSettled()
        }
    }

    @objc private func handleOneFingerZoom(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            cancelCameraAnimations()
            map.isScrollEnabled = false
            let pt = recognizer.location(in: map)
            oneFingerZoomTapPoint = pt
            oneFingerZoomOriginY = pt.y
            oneFingerZoomStartDist = max(250.0, map.camera.centerCoordinateDistance)
            oneFingerZoomDidDrag = false

        case .changed:
            let pt = recognizer.location(in: map)
            let dy = Double(pt.y - oneFingerZoomOriginY)
            if !oneFingerZoomDidDrag && abs(dy) < 6 { return }
            oneFingerZoomDidDrag = true

            let c = map.camera
            guard CLLocationCoordinate2DIsValid(c.centerCoordinate) else { return }
            // Drag down = zoom in (smaller distance); drag up = zoom out (larger distance).
            let maxDist = maxZoomDistance(forLatitude: c.centerCoordinate.latitude)
            let newDist = max(250.0, min(maxDist, oneFingerZoomStartDist * exp(-dy / 140.0)))
            let newPitch = MapPose.preferredPitch(forDistance: newDist, latitude: c.centerCoordinate.latitude)
            apply(MapPose(center: c.centerCoordinate, distance: newDist, pitch: newPitch))

        case .ended:
            map.isScrollEnabled = true
            if oneFingerZoomDidDrag {
                model.handleCameraSettled()
            } else {
                // Quick double-tap without drag -> smooth 2x zoom-in toward tapped point.
                let c = map.camera
                guard c.centerCoordinateDistance > 0 else { return }
                let tapped = map.convert(oneFingerZoomTapPoint, toCoordinateFrom: map)
                let targetCenter = (CLLocationCoordinate2DIsValid(tapped) && c.centerCoordinateDistance < 3_500_000)
                    ? tapped
                    : c.centerCoordinate
                let targetDist = max(250.0, c.centerCoordinateDistance * 0.45)
                fly(to: MapPose(center: targetCenter, distance: targetDist), animated: !reducedMotion)
            }

        case .cancelled, .failed:
            map.isScrollEnabled = true
            model.handleCameraSettled()

        default:
            break
        }
    }

    @objc private func handleTwoFingerTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        let c = map.camera
        guard c.centerCoordinateDistance > 0 else { return }
        let maxDist = maxZoomDistance(forLatitude: c.centerCoordinate.latitude)
        let targetDist = min(maxDist, c.centerCoordinateDistance * 2.2)
        fly(to: MapPose(center: c.centerCoordinate, distance: targetDist), animated: !reducedMotion)
    }

    @objc private func handleMapTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        guard camera.perspective == .local || camera.perspective.isUrban else { return }
        let point = recognizer.location(in: map)
        let coord = map.convert(point, toCoordinateFrom: map)
        guard CLLocationCoordinate2DIsValid(coord) else { return }
        if camera.perspective.isUrban {
            if let place = camera.progress?.atlas.municipality(at: coord) {
                model.onTapCity?(place)
            } else if camera.perspective == .city {
                model.onTapDimFog?(coord)
            }
        } else {
            model.onTapDimFog?(coord)
        }
    }

    // MARK: MKMapViewDelegate (Strictly Read-Only — Never Calls setCamera!)

    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
        guard !applyingCamera, !map.bounds.isEmpty else { return }
        sync()
    }

    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        guard !applyingCamera, flight == nil, momentumLink == nil else { return }
        sync()
        model.handleCameraSettled()
    }

    private func sync() {
        let c = map.camera
        guard c.centerCoordinateDistance > 0, CLLocationCoordinate2DIsValid(c.centerCoordinate) else { return }
        camera.pose = MapPose(center: c.centerCoordinate, distance: c.centerCoordinateDistance, pitch: c.pitch)

        if let store = lastWorldStore {
            refreshGPUFog(worldStore: store)
            refreshPins(worldStore: store)
        }
        regionalManager?.syncCamera(pose: camera.pose, obstacleRects: overviewObstacleRects())
    }

    private func refreshGPUFog(worldStore: WorldStore) {
        syncUrbanOverlay()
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

    private func syncUrbanOverlay() {
        guard camera.perspective.isUrban, let progress = camera.progress else {
            if let urbanOverlay {
                map.removeOverlay(urbanOverlay)
                self.urbanOverlay = nil
                urbanID = nil
                urbanCutouts = []
            }
            return
        }
        let metro = camera.perspective == .metro
        let area = metro ? progress.atlas.metro : progress.atlas.city
        let explored = metro ? (progress.metroIDs.isEmpty ? [] : [area]) : progress.exploredCities
        if urbanID != area.id || urbanCutouts != explored {
            if let urbanOverlay { map.removeOverlay(urbanOverlay) }
            urbanID = area.id
            urbanCutouts = explored
            // Like the globe, leave explored places at their natural satellite brightness.
            let margin = MKMapPointsPerMeterAtLatitude(area.center.latitude) * 600_000
            let rect = area.bounds.insetBy(dx: -margin, dy: -margin).intersection(.world)
            let corners = [MKMapPoint(x: rect.minX, y: rect.minY), MKMapPoint(x: rect.maxX, y: rect.minY),
                           MKMapPoint(x: rect.maxX, y: rect.maxY), MKMapPoint(x: rect.minX, y: rect.maxY)]
            let veil = MKPolygon(points: corners, count: corners.count, interiorPolygons: explored.flatMap(\.mapPolygons))
            let overlay = MKMultiPolygon([veil])
            urbanOverlay = overlay
            map.addOverlay(overlay, level: .aboveLabels)
        }
        if let urbanOverlay {
            map.renderer(for: urbanOverlay)?.alpha = urbanAlpha
        }
    }

    private var urbanAlpha: CGFloat {
        let d = camera.pose.distance
        return min(1, max(0, (d - MapPose.cityStart) / 6_000), max(0, (650_000 - d) / 100_000))
    }

    private func refreshPins(worldStore: WorldStore) {
        let distance = camera.pose.distance
        // Option 2C Hybrid Pin Handoff:
        // < 38 km: Pooled PinLayerView above fog (120 Hz + Apple Photos morph)
        // >= 38 km: Native clusterable MKAnnotationView (exact 3D globe + far-side culling)
        pinLayer.update(
            on: map,
            distance: distance,
            canSelectPins: camera.perspective == .local,
            activePins: worldStore.activePins,
            liveDropPins: worldStore.liveDropPins,
            completedPins: worldStore.completedPins,
            userLocation: model.userLocation,
            tappedDimCoordinate: model.tappedDimCoordinate,
            selectedPinID: model.selectedPinID,
            reducedMotion: reducedMotion
        )

        // Hide overview visited dots/clusters once zoomed out to US Region / Globe
        // so regional progress pills sit unobstructed over the Earth.
        let wantOverviewPins = distance >= 38_000 && camera.pose.scaleDistance < 1_600_000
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

    private func overviewObstacleRects() -> [CGRect] {
        guard showingOverviewPins else { return [] }
        return map.annotations.compactMap { ann in
            guard ann is OverviewVisitedAnnotation || ann is MKClusterAnnotation,
                  let view = map.view(for: ann),
                  !view.isHidden,
                  view.alpha > 0.05 else {
                return nil
            }
            return view.frame
        }
    }

    // MARK: Renderers & Native Globe Annotations

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let urbanOverlay, overlay === urbanOverlay {
            let renderer = MKMultiPolygonRenderer(multiPolygon: urbanOverlay)
            renderer.lineWidth = 0
            renderer.fillColor = UIColor(red: 0.0235, green: 0.0392, blue: 0.0706, alpha: 0.50)
            renderer.alpha = urbanAlpha
            return renderer
        }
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
            view.isEnabled = false
            view.canShowCallout = false
            view.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
            view.layer.cornerRadius = 5
            view.backgroundColor = .white
            view.layer.borderWidth = 1.5
            view.layer.borderColor = (UIColor(resource: .appPrimary)).cgColor
            view.layer.shadowColor = UIColor.black.cgColor
            view.layer.shadowOpacity = 0.35
            view.layer.shadowRadius = 3
            view.layer.shadowOffset = CGSize(width: 0, height: 1)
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
            view.backgroundColor = UIColor(red: 0.071, green: 0.086, blue: 0.125, alpha: 0.90)
            view.layer.borderWidth = 1.5
            view.layer.borderColor = UIColor.white.cgColor
            view.subviews.forEach { $0.removeFromSuperview() }
            let lbl = UILabel(frame: view.bounds)
            lbl.text = "\(cluster.memberAnnotations.count)"
            lbl.textAlignment = .center
            lbl.font = .monospacedDigitSystemFont(ofSize: 10, weight: .bold)
            lbl.textColor = .white
            view.addSubview(lbl)
            return view
        }

        return nil
    }

    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
        mapView.deselectAnnotation(view.annotation, animated: false)
        if let cluster = view.annotation as? MKClusterAnnotation {
            model.zoomIntoCluster(at: cluster.coordinate, reducedMotion: reducedMotion)
        }
    }

    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: Error) {
        guard window != nil, (error as? URLError)?.code != .cancelled else { return }
        camera.failure = "Satellite imagery couldn't load. Check your connection and try again."
    }
}

private extension CityArea {
    var mapPolygons: [MKPolygon] {
        guard estimated else { return polygons }
        // Estimated areas use a radius for scoring and have no boundary file.
        let rect = bounds
        let points = (0..<64).map { index in
            let angle = Double(index) * 2 * .pi / 64
            return MKMapPoint(x: rect.midX + cos(angle) * rect.width / 2,
                              y: rect.midY + sin(angle) * rect.height / 2)
        }
        return [MKPolygon(points: points, count: points.count)]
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
