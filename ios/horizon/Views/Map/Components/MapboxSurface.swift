import MapboxMaps
import CoreLocation
import UIKit

final class MapboxSurface: UIView {
    private let model: MapScreenModel
    private let shield = FogGuard()
    private var camera: MapCameraModel { model.camera }
    private var installed: MapCoverage?
    private var lastPlayer: CGPoint?
    private var ready = false
    var reducedMotion = false
    private let map: MapboxMaps.MapView
    private var observers: [AnyCancelable] = []
    private var annotations: [MapMarker: ViewAnnotation] = [:]
    private var guardAnchor: ViewAnnotation?
    private var zoomOffset = 0.0
    private var laidOut = false
    private let veil = "horizon-fog"
    private let area = "horizon-explored"

    private var dark: Bool
    private var fogColor: UIColor {
        UIColor.appBackground.resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
    }

    init(model: MapScreenModel, token: String, dark: Bool) {
        self.dark = dark
        self.model = model
        MapboxOptions.accessToken = token
        let pose = model.camera.pose
        let style = MapboxMaps.MapStyle.standard(
            lightPreset: dark ? .dusk : .day, showPointOfInterestLabels: false, showTransitLabels: false,
            showPlaceLabels: false, showRoadLabels: false, show3dObjects: true,
            show3dBuildings: true, show3dFacades: true, show3dLandmarks: true, show3dTrees: true,
            showIndoorLabels: false, showLandmarkIconLabels: false, showLandmarkIcons: false)
        let options = MapInitOptions(mapStyle: style, cameraOptions: CameraOptions(
            center: pose.center, zoom: pose.zoom, pitch: pose.pitch))
        map = MapboxMaps.MapView(frame: .zero, mapInitOptions: options)
        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = .appBackground
        shield.setFogColor(fogColor)
        addSubview(map)
        map.alpha = 0
        map.presentationTransactionMode = .sync
        map.gestures.options.rotateEnabled = false
        map.gestures.options.pitchEnabled = true
        map.ornaments.options.scaleBar.visibility = .hidden
        map.ornaments.options.compass.visibility = .hidden
        observers = [
            map.mapboxMap.onStyleLoaded.observe { [weak self] _ in self?.installStyle() },
            map.mapboxMap.onCameraChanged.observe { [weak self] _ in self?.sync() },
            map.mapboxMap.onMapIdle.observe { [weak self] _ in self?.refreshFootprint() },
            map.mapboxMap.onMapLoadingError.observe { [weak self] error in
                if error.type == .style { self?.unavailable() }
            }
        ]
    }

    required init?(coder: NSCoder) { fatalError() }

    func updateAppearance(dark: Bool) {
        guard self.dark != dark else { return }
        self.dark = dark
        shield.setFogColor(fogColor)
        guard ready else { return }
        try? map.mapboxMap.setLayerProperty(for: veil, property: "fill-color", value: StyleColor(fogColor).rawValue)
        updateLighting()
    }

    // Change the imported basemap in place so the camera and fog layers stay intact.
    private func updateLighting() {
        try? map.mapboxMap.setStyleImportConfigProperty(for: "basemap", config: "lightPreset",
                                                       value: dark ? "dusk" : "day")
        try? map.mapboxMap.setAtmosphere(properties: [
            "color": "#99c7f5", "high-color": dark ? "#254e8b" : "#aac5df",
            "space-color": StyleColor(fogColor).rawValue,
            "star-intensity": dark ? 0.22 : 0, "horizon-blend": 0.05
        ])
    }

    func positionAttribution(top: CGFloat) {
        let y = max(8, top - map.safeAreaInsets.top)
        guard map.ornaments.options.logo.margins.y != y else { return }
        map.ornaments.options.logo = LogoViewOptions(position: .topLeading, margins: CGPoint(x: 22, y: y))
        map.ornaments.options.attributionButton = AttributionButtonOptions(
            position: .topLeading, margins: CGPoint(x: 112, y: y))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, map.frame != bounds else { return }
        laidOut = false
        let pose = camera.pose
        map.frame = bounds
        zoomOffset = log2(bounds.width / 390)
        try? map.mapboxMap.setCameraBounds(with: CameraBoundsOptions(
            maxZoom: 18.5 + zoomOffset, minZoom: max(0, 1 + zoomOffset), maxPitch: 60))
        map.mapboxMap.setCamera(to: CameraOptions(center: pose.center, zoom: pose.zoom + zoomOffset, pitch: pose.pitch))
        laidOut = true
        sync()
    }

    private func unavailable() {
        guard camera.surface === self else { return }
        camera.failure = "Check your connection and try again."
    }

    private func installStyle() {
        guard !ready, camera.surface === self else { return }
        do {
            let style = map.mapboxMap!
            try style.setProjection(StyleProjection(name: .globe))
            updateLighting()
            var elevation = RasterDemSource(id: "horizon-elevation")
            elevation.url = "mapbox://mapbox.mapbox-terrain-dem-v1"
            elevation.tileSize = 512
            elevation.maxzoom = 14
            try style.addSource(elevation)
            try style.setTerrain(Terrain(sourceId: elevation.id))

            var satellite = RasterSource(id: "horizon-satellite")
            satellite.url = "mapbox://mapbox.satellite"
            satellite.tileSize = 256
            try style.addSource(satellite)

            let coverage = model.coverage
            for id in [veil, area] {
                var source = GeoJSONSource(id: id)
                source.tolerance = 0
                source.data = geometry(coverage, inverse: id == veil)
                try style.addSource(source)
            }
            func ramp(_ start: Double, _ end: Double) -> [Any] {
                ["interpolate", ["linear"], ["zoom"], 10.3 + zoomOffset, start, 12.3 + zoomOffset, end]
            }
            try style.addLayer(with: [
                "id": "horizon-imagery", "type": "raster", "source": satellite.id, "maxzoom": 13,
                "paint": ["raster-opacity": ramp(1, 0)]
            ], layerPosition: nil)
            try style.addLayer(with: [
                "id": area, "type": "fill", "source": area,
                "paint": ["fill-color": StyleColor(UIColor.appPrimary).rawValue, "fill-opacity": ramp(0.6, 0)] as [String: Any]
            ], layerPosition: nil)
            try style.addLayer(with: [
                "id": veil, "type": "fill", "source": veil,
                "paint": ["fill-color": StyleColor(fogColor).rawValue, "fill-opacity": ramp(0, 1)] as [String: Any]
            ], layerPosition: nil)

            let anchor = ViewAnnotation(coordinate: camera.pose.center, view: shield)
            anchor.priority = 0
            anchor.allowOverlap = true
            map.viewAnnotations.add(anchor)
            guardAnchor = anchor
            installed = coverage
            ready = true
            sync()
            map.alpha = 1
        } catch {
            unavailable()
        }
    }

    private func geometry(_ coverage: MapCoverage, inverse: Bool) -> GeoJSONSourceData {
        let rings = coverage.rings.map { $0 + [$0[0]] }
        guard inverse else { return .geometry(.polygon(Polygon(rings))) }

        let edge = 85.05112878
        let outer = [(-edge, -180.0), (-edge, 180.0), (edge, 180.0), (edge, -180.0), (-edge, -180.0)]
        let world = outer.map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
        // A loop around a block leaves an island of fog inside the revealed area.
        let inverted = rings.map { Array($0.reversed()) }
        var fog = [Polygon([world] + Array(inverted.prefix(1)))]
        fog += inverted.dropFirst().map { Polygon([$0]) }
        return .geometry(.multiPolygon(MultiPolygon(fog)))
    }

    private func setCoverage(_ coverage: MapCoverage) {
        map.mapboxMap.updateGeoJSONSource(withId: veil, data: geometry(coverage, inverse: true))
        map.mapboxMap.updateGeoJSONSource(withId: area, data: geometry(coverage, inverse: false))
        refreshFootprint()
    }

    func updatePins() {
        let coverage = model.coverage
        let active = model.active, selected = model.selected
        let player = model.player, completed = model.completed
        let progress = model.reveal, pose = camera.pose
        guard ready, camera.surface === self else { return }
        if installed !== coverage {
            installed = coverage
            setCoverage(coverage)
        }

        var wanted = Set<MapMarker>()
        func show(_ pin: MapMarker, at coordinate: CLLocationCoordinate2D, priority: Int,
                  status: MapPin.Status? = nil, reveal: CGFloat = 0) {
            wanted.insert(pin)
            let isNew = annotations[pin] == nil
            let annotation: ViewAnnotation
            let view: MapPin
            if let existing = annotations[pin], let button = existing.view as? MapPin {
                annotation = existing
                view = button
                if pin == .player, lastPlayer != player {
                    annotation.annotatedFeature = .geometry(Point(coordinate))
                }
            } else {
                view = MapPin(pin)
                view.addAction(UIAction { [weak self] _ in self?.tap(pin) }, for: .touchUpInside)
                annotation = ViewAnnotation(coordinate: coordinate, view: view)
                if case .quest = pin {
                    annotation.variableAnchors = [.init(anchor: .bottom, offsetY: -9)]
                }
                annotations[pin] = annotation
            }
            let overlap = status == nil || status == .selected
            if annotation.allowOverlap != overlap { annotation.allowOverlap = overlap }
            if annotation.priority != priority { annotation.priority = priority }
            if let status {
                view.isUserInteractionEnabled = active == nil && status != .completed
                view.style(status, progress: reveal, reducedMotion: reducedMotion)
            }
            if isNew {
                map.viewAnnotations.add(annotation)
            }
        }
        if pose.fog > 0.5 {
            show(.player, at: MapAtlas.coordinate(player), priority: 500)
            lastPlayer = player
            for quest in MapQuest.catalog {
                let key = MapMarker.quest(quest)
                let rank = quest.id.rawValue
                if active == quest || selected == quest {
                    show(key, at: quest.coordinate, priority: 400, status: .selected,
                         reveal: active == quest ? progress : 0)
                } else if completed.contains(quest) {
                    if pose.zoom >= 13.5 {
                        show(key, at: quest.coordinate, priority: 200 - rank, status: .completed)
                    }
                } else if quest.available(in: completed) {
                    show(key, at: quest.coordinate, priority: 300 - rank, status: .available)
                } else if pose.zoom >= 14 {
                    show(key, at: quest.coordinate, priority: 100 - rank, status: .locked)
                }
            }
        } else {
            show(.overview, at: MapAtlas.origin, priority: 500)
        }
        for key in Array(annotations.keys) where !wanted.contains(key) {
            annotations.removeValue(forKey: key)?.remove()
        }
    }

    private func tap(_ pin: MapMarker) {
        switch pin {
        case .quest(let quest):
            model.select(model.selected == quest ? nil : quest, reducedMotion: reducedMotion)
        case .overview:
            model.navigate(.nearby, reducedMotion: reducedMotion)
        case .player: break
        }
    }

    private func syncGuard() {
        guard ready, laidOut, camera.surface === self else { return }
        guardAnchor?.visible = camera.pose.fog == 1
        guard camera.pose.fog > 0 else { return }
        guardAnchor?.annotatedFeature = .geometry(Point(camera.pose.center))
        refreshFootprint()
    }

    // Elevation tiles can arrive without a camera change. Avoid moving the
    // annotation again on idle, which would schedule another map frame.
    private func refreshFootprint() {
        guard ready, laidOut, camera.surface === self, camera.pose.fog > 0 else { return }
        let style = map.mapboxMap!
        let center = style.point(for: camera.pose.center)
        let anchor = bounds.contains(center) ? center : CGPoint(x: bounds.midX, y: bounds.midY)
        let ground = GroundProjection(bounds: bounds, coordinate: style.coordinate(for:))
        // North stays up. Keep points behind the camera below the viewport.
        let bottom = style.coordinate(for: CGPoint(x: bounds.midX, y: bounds.maxY - 1)).latitude
        let limit = bottom - abs(camera.pose.center.latitude - bottom) * 0.2

        func projected(_ coverage: MapCoverage) -> CGPath {
            let path = CGMutablePath()
            guard max(abs(ground.meters.x), abs(ground.meters.y)) < 20_000 else { return path }
            for ring in coverage.rings {
                var locations = ring
                if camera.pose.pitch > 0 {
                    for i in locations.indices where locations[i].latitude < limit {
                        locations[i].latitude = limit
                    }
                }
                var outline = style.points(for: locations)
                guard outline.count == locations.count else { return CGMutablePath() }
                // Mapbox reports every offscreen vertex as (-1, -1). Keep
                // each on its own side of the viewport so the ring stays closed.
                for i in outline.indices {
                    if outline[i] == CGPoint(x: -1, y: -1) {
                        guard let point = ground.offscreenPoint(for: locations[i]) else { return CGMutablePath() }
                        outline[i] = point
                    }
                    guard outline[i].x.isFinite, outline[i].y.isFinite else { return CGMutablePath() }
                }
                path.addLines(between: outline)
                path.closeSubpath()
            }
            return path
        }
        let footprint = projected(model.coverage)
        camera.projection = ground
        camera.footprint = footprint
        camera.previousFootprint = model.previousCoverage.map(projected)
        shield.sync(footprint, anchor: anchor, bounds: bounds)
    }

    private func sync() {
        guard ready, laidOut, camera.surface === self else { return }
        let state = map.mapboxMap.cameraState
        let zoom = state.zoom - zoomOffset
        let previous = camera.pose
        camera.pose = MapPose(center: state.center, zoom: zoom, pitch: state.pitch)
        if map.mapboxMap.isGestureInProgress {
            if abs(previous.zoom - zoom) > 0.0001 {
                let pitch = camera.pitch(at: zoom)
                if abs(pitch - state.pitch) > 0.05 {
                    map.mapboxMap.setCamera(to: CameraOptions(pitch: pitch))
                    return
                }
            } else if zoom >= 14.85, abs(previous.pitch - state.pitch) > 0.05 {
                camera.setManualPitch(state.pitch)
            }
        }
        syncGuard()
        updatePins()
    }

    func fly(to pose: MapPose, animated: Bool) {
        stop()
        let options = CameraOptions(center: pose.center, zoom: pose.zoom + zoomOffset, pitch: pose.pitch)
        let duration = camera.pose.duration(to: pose)
        if !animated {
            map.mapboxMap.setCamera(to: options)
        } else if duration < 1 {
            map.camera.ease(to: options, duration: duration, curve: .easeInOut)
        } else {
            map.camera.fly(to: options, duration: duration, curve: .easeInOut)
        }
    }

    func stop() { map.camera.cancelAnimations() }
}

private extension GroundProjection {
    // With north up, perspective scales both axes by the same factor.
    // Keep the projected direction and intersect a rectangle just outside
    // the viewport, so neither the cutout nor its glowing rim points inward.
    func offscreenPoint(for coordinate: CLLocationCoordinate2D) -> CGPoint? {
        guard screen.x > 0, screen.y > 0 else { return nil }
        let point = MapAtlas.local(coordinate)
        let dx = (point.x - meters.x) / step.x
        let dy = (point.y - meters.y) / step.y
        let extent = max(abs(dx) / (screen.x + 12), abs(dy) / (screen.y + 12))
        guard extent.isFinite, extent > 0 else { return nil }
        return CGPoint(x: screen.x + dx / extent, y: screen.y + dy / extent)
    }
}
