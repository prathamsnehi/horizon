import SwiftUI

// Retain exploration per city for this session. Only the active screen owns
// a MapKit view and its flight imagery.
@Observable
@MainActor
final class MapSession {
    private(set) var current: MapScreenModel
    @ObservationIgnored private var cityModels: [MapCity.ID: MapScreenModel]

    init() {
        let chicago = MapScreenModel(city: .chicago)
        current = chicago
        cityModels = [chicago.city.id: chicago]
    }

    private func model(for city: MapCity) -> MapScreenModel {
        if let existing = cityModels[city.id] { return existing }
        let model = MapScreenModel(city: city)
        cityModels[city.id] = model
        return model
    }

    func choose(_ city: MapCity) {
        guard city.id != current.city.id else { return }
        current.finishAnimations()
        let next = model(for: city)
        next.camera.failure = nil
        next.navigate(current.camera.perspective, reducedMotion: true)
        current = next
    }

    func activate(_ quest: MapQuest) {
        current.finishAnimations()
        setActive(quest, in: current)
    }

    func completeActive(mapQuestID: Int?) {
        if let mapQuestID, let match = MapCity.find(mapQuestID: mapQuestID) {
            choose(match.city)
            current.complete(match.quest)
        } else if let activeQuest = current.activeQuest {
            current.complete(activeQuest)
        }
    }

    func syncActiveFromStore(_ mapQuestID: Int?) {
        // Restoring an active quest must not switch the city being browsed.
        if let mapQuestID, let match = MapCity.find(mapQuestID: mapQuestID) {
            setActive(match.quest, in: model(for: match.city))
        } else {
            setActive(nil, in: current)
        }
    }

    private func setActive(_ quest: MapQuest?, in target: MapScreenModel) {
        for model in cityModels.values {
            let selection = model === target ? quest : nil
            if model.activeQuest != selection { model.activeQuest = selection }
        }
    }
}

@Observable
@MainActor
final class MapScreenModel {
    let city: MapCity
    let camera: MapCameraModel
    private var offeredQuests: [MapQuestOffer]
    fileprivate(set) var activeQuest: MapQuest?
    private(set) var completed: [MapQuest] = []
    private(set) var coverage: MapCoverage
    private(set) var pendingReveal: MapQuest?
    private(set) var coverageBeforeReveal: MapCoverage?

    var availableQuests: [MapQuestOffer] {
        offeredQuests.filter { $0.quest != activeQuest }
    }

    init(city: MapCity) {
        self.city = city
        camera = MapCameraModel(city: city)
        offeredQuests = city.initialOffers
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

    func complete(_ quest: MapQuest) {
        if activeQuest == quest { activeQuest = nil }
        guard !completed.contains(quest) else { return }
        completed.insert(quest, at: 0)
        pendingReveal = quest

        // A restored quest may be outside this session's three offers.
        guard let slot = offeredQuests.firstIndex(where: { $0.quest == quest }) else { return }
        let next = city.quests.first { candidate in
            !completed.contains(candidate) && !offeredQuests.contains { $0.quest == candidate }
        }
        if let next {
            offeredQuests[slot] = MapQuestOffer(next, in: city)
        } else {
            offeredQuests.remove(at: slot)
        }
    }

    func frameForReveal(_ quest: MapQuest, reducedMotion: Bool) {
        let bounds = quest.pocket(in: city.atlas).bounds.insetBy(dx: -90, dy: -110)
        // Jump straight to street level if we're zoomed out so fog is visible for the reveal wave.
        let animateCamera = !reducedMotion && camera.fogOpacity > 0.5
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
        offeredQuests = city.initialOffers
        activeQuest = nil
        completed = []
        coverage = MapCoverage(path: MapAtlas.initialPath, atlas: city.atlas)
    }
}
