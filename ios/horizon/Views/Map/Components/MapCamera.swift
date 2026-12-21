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

// Mapbox zoom normalized to a 390-point viewport.
struct MapPose {
    var center = MapAtlas.origin
    var zoom = 14.85
    static let defaultPitch = 48.0
    var pitch = Self.defaultPitch

    static let country = MapPose(center: .init(latitude: 38.5, longitude: -97.5), zoom: 1.91, pitch: 0)
    static let globe = MapPose(center: .init(latitude: 32, longitude: -87.63), zoom: 1, pitch: 0)

    static func tiltFraction(at zoom: Double) -> Double {
        let t = min(1, max(0, (zoom - 12.3) / 2.55))
        return t * t * (3 - 2 * t)
    }

    var fog: Double { min(1, max(0, (zoom - 10.3) / 2)) }
    var perspective: MapPerspective {
        zoom < 1.55 ? .globe : zoom < 10.3 ? .country : .nearby
    }

    static func distance(_ from: CLLocationCoordinate2D, _ to: CLLocationCoordinate2D) -> Double {
        let longitude = (to.longitude - from.longitude).remainder(dividingBy: 360)
        return hypot(longitude, to.latitude - from.latitude)
    }

    func duration(to end: MapPose) -> Double {
        let delta = abs(end.zoom - zoom)
        if delta > 12 { return end.zoom < 1.55 || zoom < 1.55 ? 4 : 3.25 }
        if delta > 3 || Self.distance(center, end.center) > 5 { return 1.6 }
        return 0.65
    }
}

@Observable final class MapCameraModel {
    var pose = MapPose()
    var projection = GroundProjection()
    var footprint = CGPath(rect: .zero, transform: nil)
    var previousFootprint: CGPath?
    private var preferredPitch = MapPose.defaultPitch
    var is3D: Bool { preferredPitch > 0 }
    var failure: String?
    @ObservationIgnored weak var surface: MapboxSurface?

    func pitch(at zoom: Double) -> Double {
        preferredPitch * MapPose.tiltFraction(at: zoom)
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
        target.pitch = pitch(at: target.zoom)
        guard let surface else { pose = target; return }
        surface.fly(to: target, animated: animated)
    }

    func frame(_ rect: CGRect, showingCard: Bool = false, animated: Bool) {
        let size = surface?.bounds.size ?? CGSize(width: 390, height: 844)
        let availableHeight = max(120, size.height - (showingCard ? 440 : 340))
        let meters = max(rect.width / 0.88, rect.height * size.width / availableHeight)
        let offset = (showingCard ? 60.0 : 8.0) * meters / max(size.width, 1)
        let center = MapAtlas.coordinate(CGPoint(x: rect.midX, y: rect.midY + offset))
        let zoom = log2(MapAtlas.metersPerPoint * 390 / meters)
        fly(to: MapPose(center: center, zoom: min(18, zoom)), animated: animated)
    }

    func focus(_ location: CGPoint, animated: Bool) {
        fly(to: MapPose(center: MapAtlas.coordinate(location)), animated: animated)
    }
}

struct MapboxView: UIViewRepresentable {
    let model: MapScreenModel
    let token: String
    let reducedMotion: Bool
    let topInset: CGFloat

    func makeUIView(context: Context) -> MapboxSurface {
        let surface = MapboxSurface(model: model, token: token, dark: context.environment.colorScheme == .dark)
        model.camera.surface = surface
        return surface
    }

    func updateUIView(_ view: MapboxSurface, context: Context) {
        view.reducedMotion = reducedMotion
        view.updateAppearance(dark: context.environment.colorScheme == .dark)
        view.positionAttribution(top: topInset)
        view.updatePins()
    }

    static func dismantleUIView(_ view: MapboxSurface, coordinator: ()) {
        view.stop()
    }
}
