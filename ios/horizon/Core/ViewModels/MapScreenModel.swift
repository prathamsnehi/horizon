import SwiftUI

@Observable
@MainActor
final class MapScreenModel {
    private static let initialChoices = Array(MapQuest.catalog.prefix(3))

    let camera = MapCameraModel()
    private(set) var selected: MapQuest?
    var expanded = false
    private(set) var choices = MapScreenModel.initialChoices
    private(set) var completed: [MapQuest] = []
    private(set) var coverage = MapCoverage(path: MapAtlas.initialPath)
    private(set) var showingReward = false
    private(set) var pendingReveal: MapQuest?
    private(set) var revealArea: MapCoverage?

    func select(_ quest: MapQuest?, reducedMotion: Bool) {
        guard pendingReveal == nil else { return }
        if let quest, !choices.contains(quest) { return }
        finishAnimations()
        expanded = false
        showingReward = false
        selected = quest
        if let quest {
            camera.frameQuest(quest.pocket.bounds.insetBy(dx: -90, dy: -110), animated: !reducedMotion)
        } else {
            camera.fly(to: MapPose(), animated: !reducedMotion)
        }
    }

    func navigate(_ perspective: MapPerspective, reducedMotion: Bool) {
        finishAnimations()
        expanded = false
        selected = nil
        showingReward = false
        switch perspective {
        case .nearby: camera.fly(to: MapPose(), animated: !reducedMotion)
        case .country: camera.fly(to: .country, animated: !reducedMotion)
        case .globe: camera.fly(to: .globe, animated: !reducedMotion)
        }
    }

    func complete(_ quest: MapQuest) {
        guard selected == quest, let slot = choices.firstIndex(of: quest) else { return }

        let next = Self.initialChoices.count + completed.count
        if next < MapQuest.catalog.count {
            choices[slot] = MapQuest.catalog[next]
        } else {
            choices.remove(at: slot)
        }

        completed.insert(quest, at: 0)
        pendingReveal = quest
        expanded = false
        selected = nil
        showingReward = true
    }

    // Commit the map change only when the quest card has finished collapsing.
    func reveal(_ quest: MapQuest, animated: Bool) {
        guard pendingReveal == quest else { return }
        pendingReveal = nil
        let pocket = quest.pocket.path
        revealArea = animated ? MapCoverage(path: pocket.subtracting(coverage.path)) : nil
        coverage = MapCoverage(path: coverage.path.union(pocket))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: "\(quest.place) discovered")
    }

    func finishAnimations() {
        if let pendingReveal { reveal(pendingReveal, animated: false) }
        revealArea = nil
        camera.revealFootprint = nil
    }

    func reset(reducedMotion: Bool) {
        navigate(.nearby, reducedMotion: reducedMotion)
        choices = Self.initialChoices
        completed = []
        coverage = MapCoverage(path: MapAtlas.initialPath)
    }
}
