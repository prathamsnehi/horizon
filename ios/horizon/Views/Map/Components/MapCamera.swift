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
    case nearby = "Nearby"
    case country = "Country"
    case globe = "Globe"

    var icon: String {
        switch self {
        case .nearby: "location.fill"
        case .country: "map"
        case .globe: "globe"
        }
    }
}

struct MapPose: Equatable {
    var center: CLLocationCoordinate2D
    var distance = FrontierFraming.defaultDistance
    static let defaultPitch = 30.0
    var pitch = Self.defaultPitch

    static func == (lhs: MapPose, rhs: MapPose) -> Bool {
        lhs.center.latitude == rhs.center.latitude
            && lhs.center.longitude == rhs.center.longitude
            && lhs.distance == rhs.distance
            && lhs.pitch == rhs.pitch
    }

    var canTilt: Bool { distance < 10_000 }

    /// Smooth log crossfade: 1.0 up to 10 km -> 0.0 at 35 km.
    var fogOpacity: Double {
        if distance <= 10_000 { return 1 }
        if distance >= 35_000 { return 0 }
        return log2(35_000 / distance) / log2(3.5)
    }

    /// Latitude-normalized altitude so perspective bands stay consistent globally.
    var scaleDistance: Double {
        distance / max(0.05, cos(center.latitude * .pi / 180))
    }

    var perspective: MapPerspective {
        if scaleDistance > 16_000_000 { return .globe }
        if distance >= 35_000 { return .country }
        return .nearby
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
            duration = from.perspective == to.perspective ? 0.36 : 0.52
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
        if abs(zoom) > 2 {
            let aboveGround = zoom > 0 ? easedProgress : 1 - easedProgress
            let tilt = min(1, abs(zoom) * aboveGround / 1.8)
            pitch = (zoom > 0 ? from.pitch : to.pitch) * (1 - smooth(tilt))
        } else {
            pitch = from.pitch + (to.pitch - from.pitch) * easedProgress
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
        didSet {
            let nextPerspective = pose.perspective
            let opacity = pose.fogOpacity
            if nextPerspective != perspective { perspective = nextPerspective }
            if abs(opacity - fogOpacity) > 0.005 || opacity == 0 || opacity == 1 {
                fogOpacity = opacity
            }
        }
    }

    private(set) var perspective = MapPerspective.nearby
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
        target.pitch = target.canTilt ? MapPose.defaultPitch : 0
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
