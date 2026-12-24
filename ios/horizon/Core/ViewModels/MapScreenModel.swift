import SwiftUI

// Retain exploration per city for this session. Only the active screen owns
// a MapKit view and its flight imagery.
@Observable
@MainActor
final class MapDemo {
    private(set) var current = MapScreenModel(city: .chicago)
    @ObservationIgnored private var visits: [MapCity.ID: MapScreenModel] = [:]

    func model(for city: MapCity) -> MapScreenModel {
        if current.city.id == city.id { return current }
        if let existing = visits[city.id] { return existing }
        let created = MapScreenModel(city: city)
        visits[city.id] = created
        return created
    }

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

    func activate(_ quest: MapQuest, in city: MapCity) {
        if current.city.id != city.id {
            current.clearActive()
        }
        for (id, model) in visits where id != city.id {
            model.clearActive()
        }
        let target = model(for: city)
        target.activate(quest)
        if current.city.id != city.id {
            choose(city)
        }
    }

    func completeActive(mapQuestID: Int?) {
        if let mapQuestID, let match = MapCity.find(mapQuestID: mapQuestID) {
            if current.city.id != match.city.id {
                choose(match.city)
            }
            current.complete(match.quest)
        } else if let active = current.active {
            current.complete(active)
        }
    }

    func syncActiveFromStore(_ activeQuest: Quest?) {
        guard let mapQuestID = activeQuest?.mapQuestID,
              let match = MapCity.find(mapQuestID: mapQuestID) else {
            current.clearActive()
            for model in visits.values { model.clearActive() }
            return
        }
        if current.city.id != match.city.id {
            current.clearActive()
        }
        for (id, model) in visits where id != match.city.id {
            model.clearActive()
        }
        let target = model(for: match.city)
        target.syncActive(match.quest)
    }
}

@Observable
@MainActor
final class MapScreenModel {
    let city: MapCity
    let camera: MapCameraModel
    private(set) var choices: [MapQuest]
    private(set) var active: MapQuest?
    private(set) var completed: [MapQuest] = []
    private(set) var coverage: MapCoverage
    private(set) var pendingReveal: MapQuest?
    private(set) var coverageBeforeReveal: MapCoverage?
    @ObservationIgnored private var nextCatalogIndex: Int

    /// Up to three available quests for Explore (excluding the active quest while in progress).
    var availableChoices: [MapQuest] {
        choices.filter { $0 != active }
    }

    var isAllCompleted: Bool {
        choices.isEmpty && active == nil
    }

    init(city: MapCity) {
        self.city = city
        camera = MapCameraModel(city: city)
        let initialCount = min(3, city.quests.count)
        choices = Array(city.quests.prefix(initialCount))
        nextCatalogIndex = initialCount
        coverage = MapCoverage(path: MapAtlas.initialPath, atlas: city.atlas)
    }

    func navigate(_ perspective: MapPerspective, reducedMotion: Bool) {
        finishAnimations()
        switch perspective {
        case .nearby: camera.fly(to: city.nearbyPose, animated: !reducedMotion)
        case .country: camera.fly(to: city.countryPose, animated: !reducedMotion)
        case .globe: camera.fly(to: city.globePose, animated: !reducedMotion)
        }
    }

    func activate(_ quest: MapQuest) {
        finishAnimations()
        active = quest
    }

    func syncActive(_ quest: MapQuest) {
        active = quest
        if !choices.contains(quest) && !completed.contains(quest) {
            if choices.count < 3 {
                choices.append(quest)
            }
        }
    }

    func clearActive() {
        active = nil
    }

    func complete(_ quest: MapQuest) {
        if let slot = choices.firstIndex(of: quest) {
            if let replacement = nextUnseenQuest() {
                choices[slot] = replacement
            } else {
                choices.remove(at: slot)
            }
        }
        if active == quest {
            active = nil
        }
        if !completed.contains(quest) {
            completed.insert(quest, at: 0)
        }
        pendingReveal = quest
    }

    private func nextUnseenQuest() -> MapQuest? {
        while nextCatalogIndex < city.quests.count {
            let candidate = city.quests[nextCatalogIndex]
            nextCatalogIndex += 1
            if !choices.contains(candidate) && !completed.contains(candidate) {
                return candidate
            }
        }
        return nil
    }

    func frameForReveal(_ quest: MapQuest, reducedMotion: Bool) {
        let bounds = quest.pocket(in: city.atlas).bounds.insetBy(dx: -90, dy: -110)
        // Jump straight to street level if we're zoomed out so fog is visible for the reveal wave.
        let animateCamera = !reducedMotion && camera.fog > 0.5
        camera.frameQuest(bounds, animated: animateCamera)
    }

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
        let initialCount = min(3, city.quests.count)
        choices = Array(city.quests.prefix(initialCount))
        nextCatalogIndex = initialCount
        active = nil
        completed = []
        coverage = MapCoverage(path: MapAtlas.initialPath, atlas: city.atlas)
    }
}
