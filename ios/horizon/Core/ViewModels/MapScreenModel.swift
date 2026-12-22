import SwiftUI

// Retain exploration per city for this session. Only the active screen owns
// a MapKit view and its flight imagery.
@Observable
@MainActor
final class MapDemo {
    private(set) var current = MapScreenModel(city: .chicago)
    @ObservationIgnored private var visits: [MapCity.ID: MapScreenModel] = [:]

    func choose(_ city: MapCity) {
        guard city.id != current.city.id else { return }
        let perspective = current.camera.perspective
        current.finishAnimations()
        visits[current.city.id] = current
        let next = visits[city.id] ?? MapScreenModel(city: city)
        next.camera.failure = nil
        next.navigate(perspective, reducedMotion: true)
        current = next
    }
}

@Observable
@MainActor
final class MapScreenModel {
    let city: MapCity
    let camera: MapCameraModel
    private(set) var selected: MapQuest?
    var expanded = false
    private(set) var choices: [MapQuest]
    private(set) var completed: [MapQuest] = []
    private(set) var coverage: MapCoverage
    private(set) var showingReward = false
    private(set) var pendingReveal: MapQuest?
    private(set) var coverageBeforeReveal: MapCoverage?

    init(city: MapCity) {
        self.city = city
        camera = MapCameraModel(city: city)
        choices = Array(city.quests.prefix(3))
        coverage = MapCoverage(path: MapAtlas.initialPath, atlas: city.atlas)
    }

    func select(_ quest: MapQuest?, reducedMotion: Bool) {
        guard pendingReveal == nil else { return }
        if let quest, !choices.contains(quest) { return }
        finishAnimations()
        expanded = false
        showingReward = false
        selected = quest
        if let quest {
            camera.frameQuest(quest.pocket(in: city.atlas).bounds.insetBy(dx: -90, dy: -110), animated: !reducedMotion)
        } else {
            camera.fly(to: city.nearbyPose, animated: !reducedMotion)
        }
    }

    func navigate(_ perspective: MapPerspective, reducedMotion: Bool) {
        finishAnimations()
        expanded = false
        selected = nil
        showingReward = false
        switch perspective {
        case .nearby: camera.fly(to: city.nearbyPose, animated: !reducedMotion)
        case .country: camera.fly(to: city.countryPose, animated: !reducedMotion)
        case .globe: camera.fly(to: city.globePose, animated: !reducedMotion)
        }
    }

    func complete(_ quest: MapQuest) {
        guard selected == quest, let slot = choices.firstIndex(of: quest) else { return }

        let next = choices.count + completed.count
        if next < city.quests.count {
            choices[slot] = city.quests[next]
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
        let pocket = quest.pocket(in: city.atlas).path
        coverageBeforeReveal = animated ? coverage : nil
        coverage = MapCoverage(path: coverage.path.union(pocket), atlas: city.atlas)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: "\(quest.place) discovered")
    }

    func finishAnimations() {
        if let pendingReveal { reveal(pendingReveal, animated: false) }
        coverageBeforeReveal = nil
        camera.previousFootprint = nil
    }

    func reset(reducedMotion: Bool) {
        navigate(.nearby, reducedMotion: reducedMotion)
        choices = Array(city.quests.prefix(3))
        completed = []
        coverage = MapCoverage(path: MapAtlas.initialPath, atlas: city.atlas)
    }
}
