//
//  WorldStore.swift
//  horizon
//
//  Decoupled @Observable projection store backed by SwiftData.
//  Observes ModelContext.didSave and debounced .NSPersistentStoreRemoteChange
//  (also deduplicating UserProfile) so MapScreen pans at 60/120 fps with
//  zero SwiftData fetches, zero % recomputations, and zero @Query storms.
//

import CoreData
import CoreLocation
import Foundation
import SwiftData

struct FogPocketSnapshot: Equatable, Identifiable, Sendable {
    let id: UUID
    let latitude: Double
    let longitude: Double
    let radiusMeters: Double
    let seed: Double
}

struct MapPinSnapshot: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case active(DiscoveryKind)
        case liveDrop(expiresAt: Date?)
        case completed(hasCoverThumbnail: Bool)
    }

    let id: UUID
    let title: String
    let placeDisplayName: String
    let latitude: Double
    let longitude: Double
    let unlockRadiusMeters: Double
    let kind: Kind
    let coverThumbnailData: Data?
    let completedAt: Date?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

@Observable
@MainActor
final class WorldStore {
    private(set) var profile: UserProfile?
    private(set) var completedQuests: [Quest] = []
    private(set) var activeQuests: [Quest] = []
    private(set) var liveDrops: [Quest] = []
    private(set) var availableQuests: [Quest] = []

    private(set) var fogPockets: [FogPocketSnapshot] = []
    private(set) var completedPins: [MapPinSnapshot] = []
    private(set) var activePins: [MapPinSnapshot] = []
    private(set) var liveDropPins: [MapPinSnapshot] = []

    private(set) var regionProgress: [String: RegionProgressValue] = [:]
    private(set) var boldnessState = BoldnessState(baseline: 2, effective: 2.0)
    private(set) var tasteSummary: LocalTasteSummary?

    /// All completed + active + currently shown Apple Place IDs for fast dedupe.
    private(set) var excludedPlaceIDs: Set<String> = []

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var remoteDebounceTask: Task<Void, Never>?

    init(container: ModelContainer) {
        self.container = container
        startObserving()
        refresh()
    }

    deinit {
        for token in observers {
            NotificationCenter.default.removeObserver(token)
        }
        remoteDebounceTask?.cancel()
    }

    /// Rebuilds all immutable projections from SwiftData using targeted
    /// scalar `#Predicate` queries.
    func refresh() {
        let context = container.mainContext
        dedupeProfiles(in: context)
        pruneExpiredLiveDrops(in: context)

        let fetchedProfiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        let currentProfile = fetchedProfiles.max(by: { $0.updatedAt < $1.updatedAt })
        self.profile = currentProfile

        let completedStatus = QuestStatus.completed.rawValue
        let activeStatus = QuestStatus.active.rawValue
        let availableStatus = QuestStatus.available.rawValue

        let completedDesc = FetchDescriptor<Quest>(
            predicate: #Predicate { $0.statusRaw == completedStatus },
            sortBy: [SortDescriptor(\.completedAt, order: .reverse)]
        )
        let activeDesc = FetchDescriptor<Quest>(
            predicate: #Predicate { $0.statusRaw == activeStatus },
            sortBy: [SortDescriptor(\.acceptedAt, order: .reverse)]
        )
        let availableDesc = FetchDescriptor<Quest>(
            predicate: #Predicate { $0.statusRaw == availableStatus },
            sortBy: [SortDescriptor(\.curatedAt, order: .reverse)]
        )

        let completed = (try? context.fetch(completedDesc)) ?? []
        let activeAll = (try? context.fetch(activeDesc)) ?? []
        let availableAll = (try? context.fetch(availableDesc)) ?? []

        // Separate daily auto-surfaced Live Drops from user-pinned active Sidequests.
        let now = Date.now
        let live = (activeAll + availableAll).filter { quest in
            quest.isLiveDrop && (quest.expiresAt.map { $0 > now } ?? true)
        }
        let liveIDs = Set(live.map(\.id))

        let pinnedActive = activeAll.filter { !liveIDs.contains($0.id) }
        let deckAvailable = availableAll.filter { !liveIDs.contains($0.id) }

        self.completedQuests = completed
        self.activeQuests = pinnedActive
        self.liveDrops = live
        self.availableQuests = deckAvailable

        self.fogPockets = completed.map {
            FogPocketSnapshot(
                id: $0.id,
                latitude: $0.latitude,
                longitude: $0.longitude,
                radiusMeters: $0.unlockRadiusMeters,
                seed: $0.unlockSeed
            )
        }

        self.completedPins = completed.map {
            MapPinSnapshot(
                id: $0.id,
                title: $0.title,
                placeDisplayName: $0.placeDisplayName,
                latitude: $0.latitude,
                longitude: $0.longitude,
                unlockRadiusMeters: $0.unlockRadiusMeters,
                kind: .completed(hasCoverThumbnail: $0.coverThumbnailData != nil),
                coverThumbnailData: $0.coverThumbnailData,
                completedAt: $0.completedAt
            )
        }

        self.activePins = pinnedActive.map {
            MapPinSnapshot(
                id: $0.id,
                title: $0.title,
                placeDisplayName: $0.placeDisplayName,
                latitude: $0.latitude,
                longitude: $0.longitude,
                unlockRadiusMeters: $0.unlockRadiusMeters,
                kind: .active($0.discoveryKind),
                coverThumbnailData: nil,
                completedAt: nil
            )
        }

        self.liveDropPins = live.map {
            MapPinSnapshot(
                id: $0.id,
                title: $0.title,
                placeDisplayName: $0.placeDisplayName,
                latitude: $0.latitude,
                longitude: $0.longitude,
                unlockRadiusMeters: $0.unlockRadiusMeters,
                kind: .liveDrop(expiresAt: $0.expiresAt),
                coverThumbnailData: nil,
                completedAt: nil
            )
        }

        let geoRecords = completed.map {
            CompletedGeoRecord(
                locality: $0.locality,
                admin1Code: $0.admin1Code,
                macroRegionCode: $0.macroRegionCode,
                countryCode: $0.countryCode,
                latitude: $0.latitude,
                longitude: $0.longitude
            )
        }
        self.regionProgress = RegionProgressEngine.aggregate(geoRecords)

        let boldnessRecords = completed.map {
            CompletedBoldnessRecord(
                tier: $0.boldnessTier,
                score: $0.boldnessScore,
                perceived: $0.perceivedBoldness,
                completedAt: $0.completedAt ?? $0.createdAt,
                categories: $0.categories,
                distanceMiles: $0.distanceMiles
            )
        }
        self.boldnessState = BoldnessProgression.evaluate(
            baseline: currentProfile?.boldnessBaseline ?? 2,
            manualOverride: currentProfile?.manualBoldnessOverride,
            manualOverrideAt: currentProfile?.manualBoldnessOverrideAt,
            completed: boldnessRecords
        )
        self.tasteSummary = BoldnessProgression.buildTasteSummary(from: boldnessRecords)

        var excluded = Set<String>()
        for quest in completed + pinnedActive + live + deckAvailable {
            if let id = quest.mkMapItemIdentifier, !id.isEmpty {
                excluded.insert(id)
            }
        }
        self.excludedPlaceIDs = excluded
    }

    func quest(withID id: UUID) -> Quest? {
        if let match = activeQuests.first(where: { $0.id == id }) { return match }
        if let match = liveDrops.first(where: { $0.id == id }) { return match }
        if let match = completedQuests.first(where: { $0.id == id }) { return match }
        return availableQuests.first(where: { $0.id == id })
    }

    func availableDeck(for areaKey: String) -> [Quest] {
        guard !areaKey.isEmpty else { return availableQuests }
        let scoped = availableQuests.filter { $0.areaKey == areaKey }
        return scoped.isEmpty ? availableQuests : scoped
    }

    // MARK: Notification Wiring

    private func startObserving() {
        let localToken = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }

        let remoteToken = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleRemoteRefresh()
            }
        }

        observers = [localToken, remoteToken]
    }

    private func scheduleRemoteRefresh() {
        remoteDebounceTask?.cancel()
        remoteDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private func dedupeProfiles(in context: ModelContext) {
        let profiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        guard profiles.count > 1 else { return }
        let sorted = profiles.sorted { $0.updatedAt > $1.updatedAt }
        for stale in sorted.dropFirst() {
            context.delete(stale)
        }
        try? context.save()
    }

    private func pruneExpiredLiveDrops(in context: ModelContext) {
        let liveOrigin = QuestOrigin.liveDrop.rawValue
        let completedStatus = QuestStatus.completed.rawValue
        let descriptor = FetchDescriptor<Quest>(
            predicate: #Predicate { $0.originRaw == liveOrigin && $0.statusRaw != completedStatus }
        )
        let candidates = (try? context.fetch(descriptor)) ?? []
        let now = Date.now
        var deletedAny = false
        for drop in candidates {
            if let exp = drop.expiresAt, exp <= now {
                context.delete(drop)
                deletedAny = true
            }
        }
        if deletedAny {
            try? context.save()
        }
    }
}
