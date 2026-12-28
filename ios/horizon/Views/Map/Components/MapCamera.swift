//
//  MapCamera.swift
//  horizon
//
//  World-scale map camera model, altitude perspective bands, smooth flights,
//  and GPU SDF shader uniforms shared with DiscoveryLayer.
//

import CoreLocation
import SwiftUI

enum MapPerspective: String, CaseIterable {
    case local = "Local"
    case city = "City"
    case metro = "Metro"
    case region = "Region"
    case globe = "Globe"

    var icon: String {
        switch self {
        case .local: "location.fill"
        case .city: "building.2.fill"
        case .metro: "building.2.crop.circle.fill"
        case .region: "map.fill"
        case .globe: "globe"
        }
    }

    var accessibilityTitle: String { rawValue + " view" }
    var isUrban: Bool { self == .city || self == .metro }
}

struct MapPose: Equatable {
    var center: CLLocationCoordinate2D
    var distance: Double
    static let defaultPitch = 48.0
    static let pitchRampStartScaleDistance = 2_250.0
    static let pitchRampEndScaleDistance = 42_000.0
    var pitch: Double

    init(
        center: CLLocationCoordinate2D,
        distance: Double? = nil,
        pitch: Double? = nil
    ) {
        let resolvedDistance = distance ?? FrontierFraming.defaultDistance(atLatitude: center.latitude)
        self.center = center
        self.distance = resolvedDistance
        self.pitch = pitch ?? Self.preferredPitch(forDistance: resolvedDistance, latitude: center.latitude)
    }

    static func == (lhs: MapPose, rhs: MapPose) -> Bool {
        lhs.center.latitude == rhs.center.latitude
            && lhs.center.longitude == rhs.center.longitude
            && lhs.distance == rhs.distance
            && lhs.pitch == rhs.pitch
    }

    /// Continuous, latitude-normalized 3D pitch curve (`48° -> 0°`) in log-altitude
    /// space. Passes cleanly below Apple MapKit's internal `35°` ceiling
    /// (`scaleDistance ≈ 3,800 m`) so zooming out or in never hits a single-frame
    /// VectorKit tilt cliff, and glides smoothly to `0°` as city fog fades out.
    static func preferredPitch(forDistance distance: Double, latitude: Double) -> Double {
        let scaleDist = distance / max(0.05, cos(latitude * .pi / 180))
        if scaleDist <= pitchRampStartScaleDistance { return defaultPitch }
        if scaleDist >= pitchRampEndScaleDistance { return 0 }
        let t = (log2(scaleDist) - log2(pitchRampStartScaleDistance))
            / (log2(pitchRampEndScaleDistance) - log2(pitchRampStartScaleDistance))
        let w = pow(t, 0.56)
        let eased = w * w * (3 - 2 * w)
        return defaultPitch * (1 - eased)
    }

    /// Latitude-normalized altitude so perspective bands stay consistent globally.
    var scaleDistance: Double {
        distance / max(0.05, cos(center.latitude * .pi / 180))
    }

    func perspective(metroStart: Double = 110_000) -> MapPerspective {
        if scaleDistance > 18_500_000 { return .globe }
        if distance >= 650_000 { return .region }
        if distance >= metroStart { return .metro }
        return distance >= 12_000 ? .city : .local
    }

    /// Approximate ground radius visible on screen (used to scale "Explore this area").
    var visibleGroundRadiusMeters: Double {
        min(15_000, max(1_500, distance * 0.42))
    }
}

struct MapFlight {
    let from: MapPose
    let to: MapPose
    let duration: Double
    var start: CFTimeInterval?

    private let zoom: Double
    private let distanceDelta: Double
    private let latitudeDelta: Double
    private let longitudeDelta: Double

    init(from: MapPose, to: MapPose) {
        self.from = from
        self.to = to
        zoom = log2(max(100, to.distance) / max(100, from.distance))
        distanceDelta = to.distance - from.distance
        latitudeDelta = to.center.latitude - from.center.latitude
        longitudeDelta = (to.center.longitude - from.center.longitude).remainder(dividingBy: 360)
        if abs(zoom) > 6 {
            duration = min(1.45, 0.65 + 0.055 * abs(zoom))
        } else if abs(zoom) > 2 || abs(longitudeDelta) > 45 {
            duration = 0.80
        } else {
            duration = from.perspective() == to.perspective() ? 0.36 : 0.52
        }
    }

    func pose(at fraction: Double) -> MapPose {
        guard fraction < 1 else { return to }
        let easedProgress = smooth(fraction)
        let distance = from.distance * exp2(zoom * easedProgress)
        let travel = abs(distanceDelta) < 1 ? easedProgress : (distance - from.distance) / distanceDelta
        let pan = smooth(travel)
        let center = CLLocationCoordinate2D(
            latitude: max(-85, min(85, from.center.latitude + latitudeDelta * pan)),
            longitude: (from.center.longitude + longitudeDelta * pan).remainder(dividingBy: 360)
        )
        let pitch: Double
        if abs(zoom) < 0.02 && abs(to.pitch - from.pitch) > 0.01 {
            pitch = from.pitch + (to.pitch - from.pitch) * easedProgress
        } else {
            pitch = MapPose.preferredPitch(forDistance: distance, latitude: center.latitude)
        }
        return MapPose(center: center, distance: distance, pitch: pitch)
    }

    private func smooth(_ progress: Double) -> Double {
        progress * progress * (3 - 2 * progress)
    }
}

@Observable
@MainActor
final class MapCameraModel {
    @ObservationIgnored var pose: MapPose {
        didSet { updateScale() }
    }

    var progress: CityProgress? {
        didSet {
            metroStart = progress?.atlas.metroStart ?? 110_000
            updateScale()
        }
    }
    @ObservationIgnored private var metroStart = 110_000.0

    private func updateScale() {
        let next = pose.perspective(metroStart: metroStart)
        if next != perspective { perspective = next }
        let d = pose.distance
        func ramp(_ lo: Double, _ hi: Double) -> Double {
            min(1, max(0, (d - lo) / (hi - lo)))
        }
        let city = 0.68 * (1 - Double(progress?.city.percentage ?? 0) / 100)
        let metro = 0.60 * (1 - Double(progress?.metro.percentage ?? 0) / 100)
        let wide = city + (metro - city) * ramp(metroStart, metroStart * 1.22)
        let opacity = (1 + (wide - 1) * ramp(10_000, 17_000)) * (1 - ramp(550_000, 650_000))
        if abs(opacity - fogOpacity) > 0.005 || opacity == 0 || opacity == 1 { fogOpacity = opacity }
    }

    private(set) var perspective = MapPerspective.local
    private(set) var fogOpacity = 1.0
    var animateFog = false
    var projection = GroundProjection()
    var cloudPhases = CloudUVPhases()
    var gpuPocketFloats: [Float] = []
    var activeRevealArea: DiscoveryArea?
    var revealNonce = 0
    var failure: String?

    /// Rolling local meter anchor (re-anchored when camera moves > 8 km, locked during reveal).
    @ObservationIgnored var atlas: MapAtlas
    @ObservationIgnored weak var surface: MapSurface?

    init(initialCenter: CLLocationCoordinate2D) {
        self.atlas = MapAtlas(initialCenter)
        self.pose = MapPose(center: initialCenter)
    }

    func fly(to destination: MapPose, animated: Bool) {
        var target = destination
        target.pitch = MapPose.preferredPitch(forDistance: target.distance, latitude: target.center.latitude)
        guard let surface else { pose = target; return }
        surface.fly(to: target, animated: animated)
    }

    func frameUnlock(center: CLLocationCoordinate2D, radiusMeters: Double, animated: Bool) {
        let desiredDistance = min(7_500, max(1_400, radiusMeters * 5.2))
        fly(to: MapPose(center: center, distance: desiredDistance), animated: animated)
    }

    func reanchorIfNeeded(for center: CLLocationCoordinate2D) -> Bool {
        // Never re-anchor while a 1.2s reveal animation is actively playing!
        guard activeRevealArea == nil else { return false }
        let localOffset = atlas.local(center)
        guard hypot(Double(localOffset.x), Double(localOffset.y)) > 8_000 else { return false }
        cloudPhases.accumulateShift(dx: Double(localOffset.x), dy: Double(localOffset.y))
        atlas = MapAtlas(center)
        return true
    }
}

struct SatelliteMap: View {
    let model: MapScreenModel
    let worldStore: WorldStore
    let reducedMotion: Bool
    let bottomInset: CGFloat

    var body: some View {
        // Subscribe only to low-frequency domain state needed by UIKit MapSurface.
        let _ = (
            worldStore.fogPockets.count,
            worldStore.activePins,
            worldStore.liveDropPins,
            worldStore.completedPins,
            worldStore.regionProgress,
            model.selectedPinID,
            model.tappedDimCoordinate?.latitude,
            model.revealingPocket?.id,
            model.userLocation?.latitude,
            model.camera.animateFog,
            model.camera.progress?.atlas.city.id,
            model.camera.progress?.metro.percentage,
            model.camera.revealNonce
        )
        NativeMap(
            model: model,
            worldStore: worldStore,
            reducedMotion: reducedMotion,
            bottomInset: bottomInset
        )
    }
}

private struct NativeMap: UIViewRepresentable {
    let model: MapScreenModel
    let worldStore: WorldStore
    let reducedMotion: Bool
    let bottomInset: CGFloat

    func makeUIView(context: Context) -> MapSurface {
        let surface = MapSurface(model: model)
        model.camera.surface = surface
        return surface
    }

    func updateUIView(_ view: MapSurface, context: Context) {
        view.update(
            worldStore: worldStore,
            bottomInset: bottomInset,
            reducedMotion: reducedMotion
        )
    }

    static func dismantleUIView(_ view: MapSurface, coordinator: ()) {
        view.stop()
    }
}
