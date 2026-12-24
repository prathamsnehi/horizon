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

extension MapCity {
    var nearbyPose: MapPose { MapPose(center: atlas.origin) }
    var countryPose: MapPose { MapPose(center: countryCenter, distance: countryDistance, pitch: 0) }

    // Keep the same axis through both overview levels. MapKit's distance
    // at the widest zoom depends on the latitude facing the camera.
    var globePose: MapPose {
        let distance = 39_800_000 * cos(countryCenter.latitude * .pi / 180)
        return MapPose(center: countryCenter, distance: distance, pitch: 0)
    }
}

// MapKit measures the line of sight to the center of the map in meters.
struct MapPose {
    var center: CLLocationCoordinate2D
    var distance = 2_350.0
    static let defaultPitch = 48.0
    var pitch = Self.defaultPitch

    var canTilt: Bool { distance < 10_000 }
    var fogOpacity: Double {
        if distance <= 10_000 { return 1 }
        if distance >= 40_000 { return 0 }
        return log2(40_000 / distance) / 2
    }

    // MapKit reports a shorter camera distance at higher latitudes even
    // when a drag has not changed the scale of the globe.
    var scaleDistance: Double {
        distance / max(0.05, cos(center.latitude * .pi / 180))
    }

    var perspective: MapPerspective {
        scaleDistance > 32_000_000 ? .globe : distance >= 40_000 ? .country : .nearby
    }
}

struct MapFlight {
    let from: MapPose
    let to: MapPose
    let duration: Double
    let isLong: Bool
    var start: CFTimeInterval?

    private let zoom: Double
    private let distanceDelta: Double
    private let latitudeDelta: Double
    private let longitudeDelta: Double

    init(from: MapPose, to: MapPose) {
        self.from = from
        self.to = to
        zoom = log2(to.distance / from.distance)
        distanceDelta = to.distance - from.distance
        latitudeDelta = to.center.latitude - from.center.latitude
        longitudeDelta = (to.center.longitude - from.center.longitude).remainder(dividingBy: 360)
        isLong = abs(zoom) > 6
        if isLong {
            duration = min(1.55, 0.65 + 0.06 * abs(zoom))
        } else if abs(zoom) > 2 || abs(longitudeDelta) > 60 {
            duration = 0.85
        } else {
            duration = from.perspective == to.perspective ? 0.38 : 0.55
        }
    }

    func pose(at fraction: Double) -> MapPose {
        guard fraction < 1 else { return to }
        let easedProgress = smooth(fraction)
        let distance = from.distance * exp2(zoom * easedProgress)
        // Tie horizontal travel to altitude to avoid a sideways rush at street level.
        let travel = abs(distanceDelta) < 1 ? easedProgress : (distance - from.distance) / distanceDelta
        let pan = smooth(travel)
        let center = CLLocationCoordinate2D(
            latitude: from.center.latitude + latitudeDelta * pan,
            longitude: (from.center.longitude + longitudeDelta * pan).remainder(dividingBy: 360))
        let pitch: Double
        if abs(zoom) > 2 {
            // Flatten the camera over the first 1.8 zoom levels above the lower endpoint.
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

@Observable final class MapCameraModel {
    // A pan changes the ground projection, but the controls only
    // need invalidation when perspective or fog changes.
    @ObservationIgnored var pose: MapPose {
        didSet {
            let nextPerspective = pose.perspective
            let opacity = pose.fogOpacity
            if nextPerspective != perspective { perspective = nextPerspective }
            if opacity != fogOpacity { fogOpacity = opacity }
        }
    }
    private(set) var perspective = MapPerspective.nearby
    private(set) var fogOpacity = 1.0
    var animateFog = false
    var projection = GroundProjection()
    var footprint = CGPath(rect: .zero, transform: nil)
    var previousFootprint: CGPath?
    var failure: String?
    @ObservationIgnored weak var surface: MapSurface?

    private let atlas: MapAtlas

    init(city: MapCity) {
        atlas = city.atlas
        pose = city.nearbyPose
    }

    func fly(to destination: MapPose, animated: Bool) {
        var target = destination
        target.pitch = target.canTilt ? MapPose.defaultPitch : 0
        guard let surface else { pose = target; return }
        surface.fly(to: target, animated: animated)
    }

    func frameQuest(_ rect: CGRect, animated: Bool) {
        let size = surface?.bounds.size ?? CGSize(width: 390, height: 844)
        let availableHeight = max(120, size.height - 220)
        let meters = max(rect.width / 0.88, rect.height * size.width / availableHeight)
        let center = atlas.coordinate(CGPoint(x: rect.midX, y: rect.midY))
        let distance = meters * max(1.8, size.height / size.width * 2.1)
        fly(to: MapPose(center: center, distance: distance), animated: animated)
    }
}

struct SatelliteMap: View {
    let model: MapScreenModel
    let reducedMotion: Bool
    let bottomInset: CGFloat
    let onOpenQuest: () -> Void

    var body: some View {
        // Subscribe to model state that MapSurface renders directly in UIKit.
        let _ = (model.activeQuest, model.coverage)
        NativeMap(model: model, reducedMotion: reducedMotion,
                  bottomInset: bottomInset, onOpenQuest: onOpenQuest)
    }
}

private struct NativeMap: UIViewRepresentable {
    let model: MapScreenModel
    let reducedMotion: Bool
    let bottomInset: CGFloat
    let onOpenQuest: () -> Void

    func makeUIView(context: Context) -> MapSurface {
        let surface = MapSurface(model: model, onOpenQuest: onOpenQuest)
        model.camera.surface = surface
        return surface
    }

    func updateUIView(_ view: MapSurface, context: Context) {
        view.update(bottomInset: bottomInset, reducedMotion: reducedMotion, onOpenQuest: onOpenQuest)
    }

    static func dismantleUIView(_ view: MapSurface, coordinator: ()) {
        view.stop()
    }
}
