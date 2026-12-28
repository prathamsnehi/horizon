//
//  ExplorePrefetcher.swift
//  horizon
//
//  Unified single-flight client pre-fetcher and orchestration service for:
//  - Silent 6-card area pre-fetching into SwiftData (0 ms Explore open feel)
//  - On-demand Map "Explore this area" curation
//  - On-demand Dim-Fog Tap ("Find Sidequests here") single-spot curation
//  - Daily auto-surfaced Live Drops (3h–24h weather/time-aware)
//
//  Replaces legacy FirstGenerationLauncher and ExploreScreenModel cleanly.
//

import CoreLocation
import Foundation
import SwiftData

struct AreaTarget: Equatable, Hashable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double
    let searchRadiusMeters: Double
    var city: CityArea? = nil
    var preferredTravel: Double? = nil

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Quantized ~3–4 km bucket key for SwiftData caching & single-flight coalescing.
    var key: String {
        if let city { return "city-" + city.id }
        let latQ = Int((latitude * 25).rounded())
        let lonQ = Int((longitude * 25).rounded())
        return "\(latQ),\(lonQ)"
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
    private(set) var spotLoadState: AreaLoadState = .idle
    private(set) var liveDropRefreshing = false
    private(set) var liveDropError: String?

    @ObservationIgnored private let service = CloudFunctionService()
    @ObservationIgnored private let discovery = MapKitDiscoveryService.shared
    @ObservationIgnored private var inFlightAreas: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var debounceTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var spotTask: Task<UUID?, Never>?
    @ObservationIgnored private var liveDropTask: Task<Void, Never>?
    @ObservationIgnored private var recentArchetypes: [String] = []

    private static let liveDropRefreshKey = "horizon.lastLiveDropRefreshKey.v1"

    func state(for areaKey: String) -> AreaLoadState {
        areaStates[areaKey] ?? .idle
    }

    // MARK: Silent Pre-Fetch & Explicit Area Curation

    func scheduleDebouncedPrefetch(
        for area: AreaTarget,
        worldStore: WorldStore,
        context: ModelContext
    ) {
        debounceTasks[area.key]?.cancel()
        debounceTasks[area.key] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            await self.ensureAreaReady(for: area, forceRefresh: false, worldStore: worldStore, context: context)
        }
    }

    /// Single-flight area curation. If already cached (> 2 fresh cards), returns immediately.
    /// If already in-flight, attaches seamlessly to the existing Task (zero duplicate calls!).
    func ensureAreaReady(
        for area: AreaTarget,
        forceRefresh: Bool,
        worldStore: WorldStore,
        context: ModelContext
    ) async {
        guard let profile = worldStore.profile else { return }

        if !forceRefresh {
            let existing = worldStore.availableQuests.filter { $0.areaKey == area.key && !$0.isLiveDrop }
            let freshEnough = existing.first.map { Date.now.timeIntervalSince($0.curatedAt) < 24 * 3600 } ?? false
            if existing.count > 2 && freshEnough {
                areaStates[area.key] = .ready
                PlaceSnapshotService.shared.prewarm(quests: existing)
                return
            }
        }

        if let existingTask = inFlightAreas[area.key] {
            await existingTask.value
            return
        }

        let task = Task { [weak self] in
            guard let self else { return }
            defer { self.inFlightAreas[area.key] = nil }
            await self.runAreaGeneration(for: area, profile: profile, worldStore: worldStore, context: context)
        }
        inFlightAreas[area.key] = task
        await task.value
    }

    func cancelArea(areaKey: String) {
        debounceTasks[areaKey]?.cancel()
        inFlightAreas[areaKey]?.cancel()
        inFlightAreas[areaKey] = nil
        areaStates[areaKey] = .idle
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

    // MARK: Tap-in-Fog Spot Curation

    func generateSpotSidequest(
        at coordinate: CLLocationCoordinate2D,
        worldStore: WorldStore,
        context: ModelContext
    ) async -> Quest? {
        spotTask?.cancel()
        guard let profile = worldStore.profile else { return nil }

        let task = Task<UUID?, Never> { [weak self] in
            guard let self else { return nil }
            guard !Task.isCancelled else { return nil }
            self.spotLoadState = .loading(startedAt: .now)
            do {
                let batch = await self.discovery.discoverForSpot(
                    target: coordinate,
                    interests: profile.interests,
                    unlockedPockets: worldStore.fogPockets,
                    excludedPlaceIDs: worldStore.excludedPlaceIDs,
                    excludedFallbackSpots: Self.fallbackExclusionSpots(from: worldStore),
                    recentlyPassedKeys: RecentlyPassedStore.activeCooldownKeys()
                )

                guard !Task.isCancelled else { return nil }

                guard !batch.candidates.isEmpty else {
                    self.spotLoadState = .empty("No public spots to unlock right here—try tapping nearby.")
                    return nil
                }

                let payloads = try await self.service.generateSpotSidequests(
                    expandedFromTapMeters: batch.expandedFromTapMeters,
                    profile: profile,
                    boldness: worldStore.boldnessState,
                    tasteSummary: worldStore.tasteSummary,
                    candidates: batch.candidates
                )

                guard !Task.isCancelled else { return nil }

                let areaKey = AreaTarget(name: "", latitude: coordinate.latitude, longitude: coordinate.longitude, searchRadiusMeters: 1500).key
                let inserted = await self.materialize(
                    payloads: payloads,
                    candidates: batch.candidates,
                    origin: .spot,
                    areaKey: areaKey,
                    initialStatus: .available,
                    context: context
                )

                guard !Task.isCancelled else { return nil }
                guard let first = inserted.first else {
                    self.spotLoadState = .empty("Couldn't find a Sidequest right there—try nearby.")
                    return nil
                }

                try? context.save()
                worldStore.refresh()
                PlaceSnapshotService.shared.prewarm(quests: [first])
                self.spotLoadState = .ready
                return first.id
            } catch {
                if !Task.isCancelled {
                    self.spotLoadState = .failed(error.localizedDescription)
                }
                return nil
            }
        }
        spotTask = task
        guard let id = await task.value else { return nil }
        return worldStore.quest(withID: id)
    }

    func cancelSpot() {
        spotTask?.cancel()
        spotTask = nil
        spotLoadState = .idle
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
            self.liveDropRefreshing = true
            self.liveDropError = nil
            defer {
                self.liveDropRefreshing = false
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
                let existingLive = (try? context.fetch(existingLiveDesc)) ?? []
                for staleDrop in existingLive {
                    context.delete(staleDrop)
                }

                let inserted = await self.materialize(
                    payloads: Array(response.sidequests.prefix(1)),
                    candidates: batch.candidates,
                    origin: .liveDrop,
                    areaKey: area.key,
                    initialStatus: .active,
                    context: context
                )
                if !inserted.isEmpty {
                    try? context.save()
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
            // Step 1: Live Mini-Scout (fresh MapKit-safe 1–3 word archetypes, never a static pool!)
            let archetypes = (try? await service.planArchetypes(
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
            let batch = await discovery.discoverForArea(
                center: area.coordinate,
                searchRadiusMeters: area.searchRadiusMeters,
                city: area.city, preferredTravel: area.preferredTravel,
                archetypes: archetypes,
                interests: profile.interests,
                unlockedPockets: worldStore.fogPockets,
                excludedPlaceIDs: worldStore.excludedPlaceIDs,
                excludedFallbackSpots: Self.fallbackExclusionSpots(from: worldStore),
                recentlyPassedKeys: RecentlyPassedStore.activeCooldownKeys()
            )
            guard !Task.isCancelled else { areaStates[area.key] = .idle; return }

            guard !batch.candidates.isEmpty else {
                areaStates[area.key] = .empty("We couldn't find enough fresh places around \(area.name). Try panning nearby.")
                return
            }

            // Step 3: Cloud Taste-Curator + Writer (6 cards: ~2 Must-See + ~4 Personal)
            let payloads = try await service.generateAreaSidequests(
                areaName: area.name,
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
            let stale = (try? context.fetch(staleDesc)) ?? []
            for old in stale where !old.isLiveDrop {
                context.delete(old)
            }

            let inserted = await materialize(
                payloads: payloads,
                candidates: batch.candidates,
                origin: .area,
                areaKey: area.key,
                initialStatus: .available,
                context: context
            )

            guard !inserted.isEmpty else {
                areaStates[area.key] = .empty("No fresh Sidequests came back. Please try again.")
                return
            }

            try? context.save()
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
        initialStatus: QuestStatus,
        context: ModelContext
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
            context.insert(quest)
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
