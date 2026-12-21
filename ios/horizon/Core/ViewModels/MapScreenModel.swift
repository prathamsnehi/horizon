import SwiftUI

@Observable
@MainActor
final class MapScreenModel {
    let camera = MapCameraModel()
    var selected: MapQuest?
    var expanded = false
    private(set) var completed: Set<MapQuest> = []
    private(set) var active: MapQuest?
    private(set) var last: MapQuest?
    private(set) var player = CGPoint.zero
    private(set) var remaining: CGFloat = 0
    private(set) var reveal: CGFloat = 0
    private(set) var shaderReady = false
    var explored: CGPath { coverage.path }
    private(set) var coverage = MapCoverage(path: MapAtlas.initialPath)
    private(set) var previousCoverage: MapCoverage?
    private(set) var showingReward = false

    func select(_ quest: MapQuest?, reducedMotion: Bool) {
        guard active == nil else { return }
        expanded = false
        showingReward = false
        selected = quest
        if let quest {
            let frame = quest.pocket.bounds.union(CGRect(origin: player, size: .zero))
            camera.frame(frame.insetBy(dx: -90, dy: -110), showingCard: true, animated: !reducedMotion)
        } else {
            camera.focus(player, animated: !reducedMotion)
        }
    }

    func navigate(_ perspective: MapPerspective, reducedMotion: Bool) {
        expanded = false
        selected = nil
        showingReward = false
        switch perspective {
        case .nearby: camera.focus(player, animated: !reducedMotion)
        case .country: camera.fly(to: .country, animated: !reducedMotion)
        case .globe: camera.fly(to: .globe, animated: !reducedMotion)
        }
    }

    var expansion: CGFloat {
        let t = min(1, max(0, (reveal * 1.2 - 0.3) / 0.65))
        return t * t * (3 - 2 * t)
    }

    func shader(for pocket: MapPocket) -> Shader {
        let ground = camera.projection
        return ShaderLibrary.discovery(.float2(ground.screen), .float2(ground.meters),
                                       .float2(ground.step), .float(ground.perspective),
                                       .float2(pocket.center), .float(pocket.radius), .float(pocket.seed),
                                       .float(reveal), .float(expansion), .color(Color("AppPrimary")))
    }

    func prepareShader() async {
        do {
            try await shader(for: MapAtlas.start).compile(as: .shapeStyle)
            shaderReady = true
        } catch {
            shaderReady = false
        }
    }

    func start(_ quest: MapQuest, reducedMotion: Bool) {
        guard active == nil, quest.available(in: completed) else { return }
        selected = nil
        showingReward = false
        let route = quest.route(from: last)
        remaining = route.length
        active = quest
        let area = route.points.reduce(quest.pocket.bounds) { $0.union(CGRect(origin: $1, size: .zero)) }
        camera.frame(area.insetBy(dx: -20, dy: -20), animated: !reducedMotion)
    }

    // Called by a view task keyed to the active quest. Reset cancels the old timeline.
    func travel(to quest: MapQuest, reducedMotion: Bool) async {
        let walk = quest.route(from: last)
        let clock = ContinuousClock()
        let start = clock.now
        while !Task.isCancelled && active == quest {
            let seconds = start.duration(to: clock.now) / .seconds(1)
            let fraction = min(1, seconds / 10)
            player = walk.position(at: fraction)
            remaining = walk.length * (1 - fraction)
            if fraction == 1 { break }
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard !Task.isCancelled, active == quest else { return }

        // Reveal the entire walk and destination in one fog update at completion.
        previousCoverage = coverage
        coverage = MapCoverage(path: explored.union(walk.trail).union(quest.pocket.path))
        completed.insert(quest)
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        let arrival = clock.now
        while !Task.isCancelled && active == quest {
            let seconds = arrival.duration(to: clock.now) / .seconds(1)
            reveal = min(1, seconds / (reducedMotion ? 0.22 : 1.2))
            if reveal == 1 { break }
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard !Task.isCancelled, active == quest else { return }
        previousCoverage = nil
        last = quest
        active = nil
        reveal = 0
        showingReward = true
        if camera.pose.fog == 1 {
            camera.focus(player, animated: !reducedMotion)
        }
        UIAccessibility.post(notification: .announcement, argument: "\(quest.place) discovered")
    }

    func reset(reducedMotion: Bool) {
        camera.surface?.stop()
        active = nil
        selected = nil
        expanded = false
        showingReward = false
        completed = []
        last = nil
        player = .zero
        remaining = 0
        reveal = 0
        previousCoverage = nil
        coverage = MapCoverage(path: MapAtlas.initialPath)
        camera.focus(.zero, animated: !reducedMotion)
    }
}
