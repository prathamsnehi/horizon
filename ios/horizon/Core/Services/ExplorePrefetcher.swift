import CoreLocation
import Foundation
import SwiftData

nonisolated enum QuickPick: String, CaseIterable, Codable, Identifiable, Sendable {
    case coffee, outdoors, hiddenGems, mustSees, food, arts, surprise

    var id: Self { self }

    var label: String {
        switch self {
        case .coffee: "Coffee"
        case .outdoors: "Outdoors"
        case .hiddenGems: "Hidden Gems"
        case .mustSees: "Must-Sees"
        case .food: "Food"
        case .arts: "Arts"
        case .surprise: "Surprise Me"
        }
    }

    var queries: [String] {
        switch self {
        case .coffee: ["coffee shop", "coffee roaster"]
        case .outdoors: ["park", "hiking trail", "botanical garden"]
        case .hiddenGems: ["tea house", "art gallery", "community garden"]
        case .mustSees: ["landmark", "museum", "national monument"]
        case .food: ["restaurant", "bakery", "food market"]
        case .arts: ["art gallery", "art museum", "performing arts"]
        case .surprise: Array(["observatory", "sculpture garden", "arcade", "pottery studio",
                               "climbing gym", "historic theater", "botanical garden"].shuffled().prefix(3))
        }
    }
}

nonisolated struct AreaTarget: Equatable, Hashable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double
    let searchRadiusMeters: Double
    var city: CityArea? = nil
    var preferredTravel: Double? = nil
    enum Scope: String, Codable, Sendable { case map, city, metro, nearby }
    var scope: Scope = .map
    var pick: QuickPick?

    static func nearby(_ fix: SelectedExploreArea) -> AreaTarget {
        AreaTarget(name: fix.name, latitude: fix.latitude, longitude: fix.longitude,
                   searchRadiusMeters: 2_500, scope: .nearby)
    }

    @MainActor static func saved(_ profile: UserProfile?) -> AreaTarget? {
        guard let profile, let coordinate = profile.exploreCoordinate,
              !profile.exploreAreaName.isEmpty else { return nil }
        return AreaTarget(name: profile.exploreAreaName, latitude: coordinate.latitude,
                          longitude: coordinate.longitude, searchRadiusMeters: profile.defaultMobilityRadiusMeters,
                          preferredTravel: profile.defaultMobilityRadiusMeters,
                          scope: profile.exploreIncludesMetro ? .metro : .city)
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var key: String {
        let bucket = "\(Int((latitude * 25).rounded())),\(Int((longitude * 25).rounded()))"
        let base: String
        switch scope {
        case .map: base = city.map { "city-" + $0.id } ?? bucket
        case .nearby: base = "nearby-" + bucket
        case .city, .metro: base = "\(scope.rawValue)-\(name)-\(bucket)"
        }
        return base + (pick.map { "-" + $0.rawValue } ?? "")
    }
}

enum AreaLoadState: Equatable {
    case idle
    case loading(startedAt: Date)
    case completing
    case ready
    case empty(String)
    case failed(String)
}

@Observable
@MainActor
final class ExplorePrefetcher {
    private(set) var areaStates: [String: AreaLoadState] = [:]
    private(set) var liveDropError: String?

    @ObservationIgnored private let service = CloudFunctionService()
    @ObservationIgnored private let discovery = MapKitDiscoveryService.shared
    @ObservationIgnored private var inFlightAreas: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var liveDropTask: Task<Void, Never>?
    @ObservationIgnored private var recentArchetypes: [String] = []

    private static let liveDropRefreshKey = "horizon.lastLiveDropRefreshKey.v1"

    func state(for areaKey: String) -> AreaLoadState {
        areaStates[areaKey] ?? .idle
    }

    // MARK: Silent Pre-Fetch & Explicit Area Curation

    func cards(for area: AreaTarget, in store: WorldStore) -> [Quest] {
        let excluded = Set((store.activeQuests + store.completedQuests + store.liveDrops).map(\.placeKey))
            .union(RecentlyPassedStore.activeCooldownKeys())
        let center = CLLocation(latitude: area.latitude, longitude: area.longitude)
        let key = area.key
        return store.availableQuests.filter {
            guard $0.areaKey == key, !$0.isLiveDrop, !excluded.contains($0.placeKey) else { return false }
            return area.scope != .nearby || CLLocation(latitude: $0.latitude, longitude: $0.longitude)
                .distance(from: center) <= area.searchRadiusMeters
        }
    }

    /// Keep partial decks until exhausted or stale.
    /// If already in-flight, attaches seamlessly to the existing Task (zero duplicate calls!).
    func ensureAreaReady(
        for area: AreaTarget,
        forceRefresh: Bool,
        worldStore: WorldStore,
        context: ModelContext
    ) async {
        guard let profile = worldStore.profile else { return }

        if let existingTask = inFlightAreas[area.key] {
            await existingTask.value
            return
        }

        if !forceRefresh {
            let existing = cards(for: area, in: worldStore)
            let freshEnough = existing.first.map { Date.now.timeIntervalSince($0.curatedAt) < (area.scope == .nearby ? 900 : 86400) } ?? false
            if freshEnough {
                areaStates[area.key] = .ready
                PlaceSnapshotService.shared.prewarm(quests: existing)
                return
            }
        }

        let task = Task { [weak self] in
            guard let self else { return }
            defer { self.inFlightAreas[area.key] = nil }
            await self.runAreaGeneration(for: area, profile: profile, worldStore: worldStore, context: context)
        }
        inFlightAreas[area.key] = task
        await task.value
    }

    func dismissAreaError(for areaKey: String) {
        if case .failed = areaStates[areaKey] {
            areaStates[areaKey] = .idle
        } else if case .empty = areaStates[areaKey] {
            areaStates[areaKey] = .idle
        }
    }

    func dismissLiveDropError() {
        liveDropError = nil
    }

    // MARK: Daily Auto-Surfaced Live Drops

    func refreshDailyLiveDropIfNeeded(
        for area: AreaTarget,
        worldStore: WorldStore,
        context: ModelContext
    ) async {
        guard let profile = worldStore.profile else { return }
        let dayString = Date.now.formatted(.iso8601.year().month().day())
        let refreshToken = "\(dayString):\(area.key)"

        let minSeparation = max(8_000.0, profile.defaultMobilityRadiusMeters)
        let targetLocation = CLLocation(latitude: area.coordinate.latitude, longitude: area.coordinate.longitude)
        let hasNearbyLive = worldStore.liveDrops.contains { drop in
            guard !drop.isExpired else { return false }
            let loc = CLLocation(latitude: drop.latitude, longitude: drop.longitude)
            return loc.distance(from: targetLocation) < minSeparation
        }
        if hasNearbyLive || UserDefaults.standard.string(forKey: Self.liveDropRefreshKey) == refreshToken {
            return
        }
        if let existing = liveDropTask {
            await existing.value
            return
        }

        let task = Task { [weak self] in
            guard let self else { return }
            self.liveDropError = nil
            defer {
                self.liveDropTask = nil
            }

            do {
                let archetypes = (try? await self.service.planArchetypes(
                    profile: profile,
                    boldness: worldStore.boldnessState,
                    count: 2,
                    recentArchetypes: self.recentArchetypes
                )) ?? []

                let batch = await self.discovery.discoverForLiveDrop(
                    center: area.coordinate,
                    mobilityRadiusMeters: profile.defaultMobilityRadiusMeters,
                    archetypes: archetypes,
                    interests: profile.interests,
                    unlockedPockets: worldStore.fogPockets,
                    excludedPlaceIDs: worldStore.excludedPlaceIDs,
                    excludedFallbackSpots: Self.fallbackExclusionSpots(from: worldStore),
                    recentlyPassedKeys: RecentlyPassedStore.activeCooldownKeys()
                )
                guard !batch.candidates.isEmpty else { return }

                let response = try await self.service.generateLiveDrops(
                    coordinate: area.coordinate,
                    profile: profile,
                    boldness: worldStore.boldnessState,
                    tasteSummary: worldStore.tasteSummary,
                    candidates: batch.candidates
                )
                // Enforce strict global cap <= 1 uncompleted Live Drop so the map stays calm.
                let liveOrigin = QuestOrigin.liveDrop.rawValue
                let completedStatus = QuestStatus.completed.rawValue
                let existingLiveDesc = FetchDescriptor<Quest>(
                    predicate: #Predicate { $0.originRaw == liveOrigin && $0.statusRaw != completedStatus }
                )
                let inserted = await self.materialize(
                    payloads: Array(response.sidequests.prefix(1)),
                    candidates: batch.candidates,
                    origin: .liveDrop,
                    areaKey: area.key,
                    initialStatus: .active
                )
                if !inserted.isEmpty {
                    for staleDrop in try context.fetch(existingLiveDesc) {
                        context.delete(staleDrop)
                    }
                    for quest in inserted { context.insert(quest) }
                    try context.save()
                    worldStore.refresh()
                    UserDefaults.standard.set(refreshToken, forKey: Self.liveDropRefreshKey)
                }
            } catch {
                if !Task.isCancelled {
                    self.liveDropError = "Couldn't refresh today's Live Drop. \(error.localizedDescription)"
                }
            }
        }
        liveDropTask = task
        await task.value
    }

    // MARK: Core Area Generation Pipeline

    private func runAreaGeneration(
        for area: AreaTarget,
        profile: UserProfile,
        worldStore: WorldStore,
        context: ModelContext
    ) async {
        areaStates[area.key] = .loading(startedAt: .now)
        do {
            var boundary = area.city
            var hub: CLLocationCoordinate2D?
            if area.scope == .city || area.scope == .metro {
                let atlas = await CityAtlasService.shared.destination(at: area.coordinate, name: area.name)
                boundary = area.scope == .metro ? atlas.metro : atlas.city
                if area.scope == .metro { hub = atlas.metroCore }
            }

            // Fixed quick picks skip the model scout and go straight to MapKit.
            let archetypes = area.pick != nil ? [] : (try? await service.planArchetypes(
                profile: profile,
                boldness: worldStore.boldnessState,
                count: 4,
                recentArchetypes: recentArchetypes
            )) ?? []
            if !archetypes.isEmpty {
                recentArchetypes = Array((recentArchetypes + archetypes.map(\.query)).suffix(12))
            }
            guard !Task.isCancelled else { areaStates[area.key] = .idle; return }

            // Step 2: On-Device Two-Track MapKit Discovery ($0, 4-layer anti-chain + 4-layer dedupe + density)
            // Unseen cards in another deck must not hide a match for a new request.
            let reserved = worldStore.activeQuests + worldStore.completedQuests + worldStore.liveDrops
            let batch = await discovery.discoverForArea(
                center: area.coordinate,
                searchRadiusMeters: boundary?.discoveryRadius ?? area.searchRadiusMeters,
                city: boundary, preferredTravel: area.preferredTravel,
                hub: hub, nearby: area.scope == .nearby, pick: area.pick,
                archetypes: archetypes,
                interests: profile.interests,
                unlockedPockets: worldStore.fogPockets,
                excludedPlaceIDs: Set(reserved.compactMap(\.mkMapItemIdentifier)),
                excludedFallbackSpots: Self.fallbackExclusionSpots(from: worldStore),
                recentlyPassedKeys: RecentlyPassedStore.activeCooldownKeys()
            )
            guard !Task.isCancelled else { areaStates[area.key] = .idle; return }

            guard !batch.candidates.isEmpty else {
                areaStates[area.key] = .empty("We couldn't find enough fresh places around \(area.name). Try another pick or area.")
                return
            }

            // Step 3: Cloud Taste-Curator + Writer (6 cards: ~2 Must-See + ~4 Personal)
            let payloads = try await service.generateAreaSidequests(
                areaName: area.name,
                scope: area.scope,
                pick: area.pick,
                profile: profile,
                boldness: worldStore.boldnessState,
                tasteSummary: worldStore.tasteSummary,
                candidates: batch.candidates
            )
            guard !Task.isCancelled else { areaStates[area.key] = .idle; return }

            // Replace only unaccepted (.available) non-liveDrop cards for this areaKey;
            // NEVER touch .active pinned Sidequests, .completed memories, or other areas!
            let availableStatus = QuestStatus.available.rawValue
            let areaKey = area.key
            let staleDesc = FetchDescriptor<Quest>(
                predicate: #Predicate { $0.statusRaw == availableStatus && $0.areaKey == areaKey }
            )
            let inserted = await materialize(
                payloads: payloads,
                candidates: batch.candidates,
                origin: .area,
                areaKey: area.key,
                initialStatus: .available
            )

            guard !inserted.isEmpty else {
                areaStates[area.key] = .empty("No fresh Sidequests came back. Please try again.")
                return
            }

            for old in try context.fetch(staleDesc) where !old.isLiveDrop {
                context.delete(old)
            }
            for quest in inserted { context.insert(quest) }
            try context.save()
            worldStore.refresh()
            PlaceSnapshotService.shared.prewarm(quests: inserted)

            areaStates[area.key] = .completing
            try? await Task.sleep(for: .milliseconds(320))
            areaStates[area.key] = .ready
        } catch {
            if Task.isCancelled {
                areaStates[area.key] = .idle
            } else {
                areaStates[area.key] = .failed(error.localizedDescription)
            }
        }
    }

    private func materialize(
        payloads: [GeneratedSidequestPayload],
        candidates: [DiscoveredCandidate],
        origin: QuestOrigin,
        areaKey: String,
        initialStatus: QuestStatus
    ) async -> [Quest] {
        let byPID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.pid, $0) })
        var created: [Quest] = []

        for item in payloads {
            guard let candidate = byPID[item.pid] else { continue }
            let tags = await WorldAtlas.shared.tagOffline(coordinate: candidate.coordinate)
            let expiresAt = item.expiresAtMs.map { Date(timeIntervalSince1970: $0 / 1000.0) }
            let quest = Quest(
                title: item.title,
                actionDescription: item.actionDescription,
                whyHere: item.whyHere,
                estimatedActivityMinutes: item.estimatedActivityMinutes,
                categories: item.categories,
                status: initialStatus,
                boldnessTier: item.boldnessTier,
                boldnessScore: item.boldnessScore,
                discoveryKind: item.discoveryKind,
                origin: origin,
                areaKey: areaKey,
                curatedAt: .now,
                expiresAt: expiresAt,
                liveReason: item.liveReason,
                mkMapItemIdentifier: candidate.mapItemIdentifier,
                placeDisplayName: candidate.name,
                locality: candidate.locality,
                latitude: candidate.coordinate.latitude,
                longitude: candidate.coordinate.longitude,
                distanceMiles: candidate.distanceMeters / 1_609.344,
                admin1Code: tags.admin1Code,
                macroRegionCode: tags.macroRegionCode,
                countryCode: tags.countryCode,
                unlockScale: item.unlockScale,
                unlockRadiusMeters: item.unlockRadiusMeters
            )
            created.append(quest)
        }
        return created
    }

    private static func fallbackExclusionSpots(from worldStore: WorldStore) -> [(name: String, coordinate: CLLocationCoordinate2D)] {
        (worldStore.completedQuests + worldStore.activeQuests + worldStore.liveDrops).map {
            ($0.placeDisplayName, $0.coordinate)
        }
    }
}

private extension Quest {
    var placeKey: String {
        RecentlyPassedStore.canonicalKey(identifier: mkMapItemIdentifier, name: placeDisplayName, coordinate: coordinate)
    }
}
