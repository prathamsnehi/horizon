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
    // for a full globe depends on the latitude facing the camera.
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
    var fog: Double { min(1, max(0, log2(40_000 / distance) / 2)) }

    // MapKit reports a shorter camera distance at higher latitudes even
    // when a drag has not changed the scale of the globe.
    var scaleDistance: Double {
        distance / max(0.05, cos(center.latitude * .pi / 180))
    }

    var perspective: MapPerspective {
        scaleDistance > 32_000_000 ? .globe : distance >= 40_000 ? .country : .nearby
    }

    // At continental distances the center can travel thousands of kilometers.
    // Do most of that travel high above the map to avoid a sideways rush at street level.
    func interpolated(to end: MapPose, fraction: Double) -> MapPose {
        let t = fraction * fraction * (3 - 2 * fraction)
        let height = distance * pow(end.distance / distance, t)
        let range = end.distance - distance
        let travel = abs(range) < 1 ? t : (height - distance) / range
        let pan = travel * travel * (3 - 2 * travel)
        let longitude = (end.center.longitude - center.longitude).remainder(dividingBy: 360)
        let point = CLLocationCoordinate2D(
            latitude: center.latitude + (end.center.latitude - center.latitude) * pan,
            longitude: (center.longitude + longitude * pan).remainder(dividingBy: 360))
        let tilt = min(1, max(0, log2(height / min(distance, end.distance)) / 1.8))
        let angle = abs(log2(end.distance / distance)) > 2
            ? (distance < end.distance ? pitch : end.pitch) * (1 - tilt * tilt * (3 - 2 * tilt))
            : pitch + (end.pitch - pitch) * t
        return MapPose(center: point, distance: height, pitch: angle)
    }

    func isLongFlight(to end: MapPose) -> Bool {
        abs(log2(end.distance / distance)) > 6
    }

    func duration(to end: MapPose) -> Double {
        if isLongFlight(to: end) { return min(1.55, 0.65 + 0.06 * abs(log2(end.distance / distance))) }
        let longitude = (end.center.longitude - center.longitude).remainder(dividingBy: 360)
        if abs(log2(end.distance / distance)) > 2 || abs(longitude) > 60 { return 0.85 }
        return perspective == end.perspective ? 0.38 : 0.55
    }
}

@Observable final class MapCameraModel {
    // A pan changes the ground projection, but the header and sheet only
    // need invalidation when their controls actually change.
    @ObservationIgnored var pose: MapPose {
        didSet {
            if pose.perspective != perspective { perspective = pose.perspective }
            if pose.canTilt != canTilt { canTilt = pose.canTilt }
            if pose.fog != fog { fog = pose.fog }
        }
    }
    private(set) var perspective = MapPerspective.nearby
    private(set) var canTilt = true
    private(set) var fog = 1.0
    var animateFog = false
    var projection = GroundProjection()
    var footprint = CGPath(rect: .zero, transform: nil)
    var previousFootprint: CGPath?
    private var preferredPitch = MapPose.defaultPitch
    var is3D: Bool { preferredPitch > 0 }
    var failure: String?
    @ObservationIgnored weak var surface: MapSurface?

    private let atlas: MapAtlas

    init(city: MapCity) {
        atlas = city.atlas
        pose = city.nearbyPose
    }

    func setManualPitch(_ degrees: Double) {
        preferredPitch = degrees > 0.5 ? min(60, degrees) : 0
    }

    func toggle3D(animated: Bool) {
        preferredPitch = is3D ? 0 : MapPose.defaultPitch
        fly(to: pose, animated: animated)
    }

    func fly(to destination: MapPose, animated: Bool) {
        var target = destination
        target.pitch = target.canTilt ? preferredPitch : 0
        guard let surface else { pose = target; return }
        surface.fly(to: target, animated: animated)
    }

    func frameQuest(_ rect: CGRect, animated: Bool) {
        let size = surface?.bounds.size ?? CGSize(width: 390, height: 844)
        let availableHeight = max(120, size.height - 440)
        let meters = max(rect.width / 0.88, rect.height * size.width / availableHeight)
        let offset = -35 * meters / max(size.width, 1)
        let center = atlas.coordinate(CGPoint(x: rect.midX, y: rect.midY + offset))
        let distance = meters * max(1.8, (size.height - 175) / size.width * 2.1)
        fly(to: MapPose(center: center, distance: distance), animated: animated)
    }
}

struct SatelliteMap: View, Animatable {
    let model: MapScreenModel
    let reducedMotion: Bool
    var bottomInset: CGFloat

    // Keep the bottom of the live imagery against the moving edge of the sheet.
    var animatableData: CGFloat {
        get { bottomInset }
        set { bottomInset = newValue }
    }

    var body: some View {
        NativeMap(model: model, reducedMotion: reducedMotion, bottomInset: bottomInset)
    }
}

private struct NativeMap: UIViewRepresentable {
    let model: MapScreenModel
    let reducedMotion: Bool
    let bottomInset: CGFloat

    func makeUIView(context: Context) -> MapSurface {
        let surface = MapSurface(model: model)
        model.camera.surface = surface
        return surface
    }

    func updateUIView(_ view: MapSurface, context: Context) {
        view.update(bottomInset: bottomInset, reducedMotion: reducedMotion)
    }

    static func dismantleUIView(_ view: MapSurface, coordinator: ()) {
        view.stop()
    }
}
