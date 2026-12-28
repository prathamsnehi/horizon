//
//  MapKitDiscoveryService.swift
//  horizon
//
//  On-device Apple MapKit spatial discovery engine ($0, Attachment 6 clean).
//  Implements two-track discovery (Track 1: Must-See Icons & Broad Density
//  Probes; Track 2: Live Mini-Scout 1–3 word archetypes), 4-layer anti-chain
//  filtering, 4-layer duplicate prevention, coastline-corrected local POI
//  density estimation, sliding-window throttle protection, and a 10-minute
//  quantized spatial cache.
//

import CoreLocation
import Foundation
import MapKit

// MARK: - Domain DTOs (Sendable across actor boundary)

enum DensityTier: String, Codable, Sendable {
    case urbanCore
    case midUrban
    case suburban
    case sparseRural
}

struct DiscoveredCandidate: Identifiable, Sendable {
    var id: String { pid }
    let pid: String
    let mapItemIdentifier: String?
    let alternateIdentifiers: [String]
    let name: String
    let category: String
    let coordinate: CLLocationCoordinate2D
    let locality: String?
    let distanceMeters: Double
    let isExploredArea: Bool
    let isIconicCandidate: Bool
    let densityTier: DensityTier
    let localDensityRadiusMeters: Double
    let domain: String?
}

struct DiscoveryBatch: Sendable {
    let candidates: [DiscoveredCandidate]
    let expandedFromTapMeters: Double?
    let frontierExpanded: Bool
}

struct ArchetypeQuery: Codable, Equatable, Sendable {
    let query: String
    let targetTier: BoldnessTier
}

struct RecentlyPassedEntry: Codable, Sendable {
    let key: String
    let passedAt: Date
}

// MARK: - Recently-Passed Local Cooldown (Layer 4 Duplicate Prevention)

enum RecentlyPassedStore {
    private static let storageKey = "horizon.recentlyPassedPlaces.v1"
    private static let cooldownSeconds: TimeInterval = 10 * 24 * 3600 // 10 days
    private static let maxEntries = 200

    static func record(identifier: String?, name: String, coordinate: CLLocationCoordinate2D) {
        let key = canonicalKey(identifier: identifier, name: name, coordinate: coordinate)
        var entries = loadValid()
        entries.removeAll { $0.key == key }
        entries.append(RecentlyPassedEntry(key: key, passedAt: .now))
        if entries.count > maxEntries {
            entries = Array(entries.suffix(maxEntries))
        }
        if let encoded = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }

    static func activeCooldownKeys() -> Set<String> {
        Set(loadValid().map(\.key))
    }

    nonisolated static func canonicalKey(identifier: String?, name: String, coordinate: CLLocationCoordinate2D) -> String {
        if let id = identifier, !id.isEmpty { return "id:\(id)" }
        let norm = name.lowercased().filter { $0.isLetter || $0.isNumber }
        let latBucket = Int((coordinate.latitude * 1000).rounded())
        let lonBucket = Int((coordinate.longitude * 1000).rounded())
        return "geo:\(norm):\(latBucket),\(lonBucket)"
    }

    private static func loadValid() -> [RecentlyPassedEntry] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([RecentlyPassedEntry].self, from: data) else {
            return []
        }
        let cutoff = Date.now.addingTimeInterval(-cooldownSeconds)
        return decoded.filter { $0.passedAt > cutoff }
    }
}

// MARK: - Actor Discovery Service

actor MapKitDiscoveryService {
    static let shared = MapKitDiscoveryService()

    private struct RawPOI: Sendable {
        let identifier: String?
        let alternateIdentifiers: [String]
        let name: String
        let category: MKPointOfInterestCategory?
        let categoryName: String
        let coordinate: CLLocationCoordinate2D
        let locality: String?
        let hostDomain: String?
        let phoneNumber: String?
        let fromIconicProbe: Bool
        let matchedInterest: Bool
    }

    private struct ProbeDensity: Sendable {
        let anchor: CLLocationCoordinate2D
        let radiusMeters: Double
        let tier: DensityTier
    }

    private struct CacheEntry: Sendable {
        let items: [RawPOI]
        let storedAt: Date
    }

    // Throttle & cache state
    private var requestTimestamps: [Date] = []
    private var cooldownUntil: Date?
    private var spatialCache: [String: CacheEntry] = [:]
    private let maxRequestsPerMinute = 40
    private let cacheTTL: TimeInterval = 600 // 10 minutes
    private let maxCacheEntries = 64

    // MARK: Curated Broad Explorable Categories (Deliberately omits .store & utilities)

    private static let broadExplorableCategories: [MKPointOfInterestCategory] = [
        .cafe, .bakery, .restaurant, .brewery, .winery, .distillery, .foodMarket,
        .park, .nationalPark, .hiking, .beach, .marina,
        .nationalMonument, .zoo, .aquarium,
        .museum, .theater, .library, .landmark, .castle, .fortress,
        .planetarium, .musicVenue, .nightlife, .bowling, .movieTheater, .fairground
    ]

    private static let iconicCategories: Set<MKPointOfInterestCategory> = [
        .landmark, .nationalMonument, .museum, .park, .nationalPark,
        .beach, .zoo, .aquarium, .castle, .fortress,
        .planetarium, .theater, .marina
    ]

    private static let blockedCategories: Set<MKPointOfInterestCategory> = [
        .atm, .bank, .gasStation, .evCharger, .parking, .pharmacy, .hospital,
        .police, .fireStation, .postOffice, .carRental, .laundry, .mailbox,
        .restroom, .school, .airport, .publicTransport, .store
    ]

    private static let civicExemptCategories: Set<MKPointOfInterestCategory> = [
        .park, .nationalPark, .library, .museum, .beach, .hiking, .landmark, .nationalMonument
    ]

    // MARK: Public Entry Points

    func discoverForArea(
        center: CLLocationCoordinate2D,
        searchRadiusMeters: Double,
        city: CityArea? = nil, preferredTravel: Double? = nil,
        archetypes: [ArchetypeQuery],
        interests: [String],
        unlockedPockets: [FogPocketSnapshot],
        excludedPlaceIDs: Set<String>,
        excludedFallbackSpots: [(name: String, coordinate: CLLocationCoordinate2D)],
        recentlyPassedKeys: Set<String>
    ) async -> DiscoveryBatch {
        let clampedRadius = min(city == nil ? 15_000 : 90_000, max(1_500, searchRadiusMeters))
        let (frontier, expanded) = selectFrontierAnchors(
            center: city?.center ?? center,
            mobilityRadius: clampedRadius,
            unlocked: unlockedPockets
        )
        let anchors: [CLLocationCoordinate2D]
        if let city {
            let outer = frontier.filter { city.contains($0) }
            anchors = [center] + outer + [city.center]
        } else {
            anchors = frontier
        }
        let probeRadius = min(clampedRadius <= 4_000 ? 1_500 : 2_000, MKLocalPointsOfInterestRequest.maxRadius)

        var rawItems: [RawPOI] = []
        var densities: [ProbeDensity] = []

        // Track 1: Standardized broad explorable POI probes (Iconic + Density)
        let spatialAnchors = clampedRadius > 8_000 ? Array(anchors.prefix(2)) : anchors
        for anchor in spatialAnchors {
            let items = await runBroadPOIProbe(center: anchor, radiusMeters: probeRadius)
            let d = estimateDensity(for: items, anchor: anchor, probeRadiusMeters: probeRadius)
            densities.append(d)
            rawItems.append(contentsOf: items)
        }

        // Track 2: Live Mini-Scout semantic 1–3 word archetypes (Your Own Path)
        let queries = archetypes.isEmpty
            ? fallbackQueries(for: interests)
            : archetypes.prefix(clampedRadius > 8_000 ? 3 : 2).map(\.query)
        let searchSpanMeters = min(clampedRadius * 1.4, clampedRadius > 8_000 ? 13_000 : 6_000)

        for (index, phrase) in queries.enumerated() {
            let wide = city != nil && index == queries.count - 1
            let anchor = wide ? (city?.center ?? center) : (anchors.indices.contains(index) ? anchors[index] : center)
            let items = await runSemanticSearch(
                query: phrase,
                center: anchor,
                spanMeters: wide ? clampedRadius * 2 : searchSpanMeters,
                strictRegion: true
            )
            rawItems.append(contentsOf: items)
        }

        if let city {
            rawItems = rawItems.filter { city.contains($0.coordinate) && distanceMeters($0.coordinate, center) <= 100_000 }
        }
        let candidates = buildFinalCandidates(
            rawItems: rawItems,
            densities: densities,
            referenceCenter: center,
            mobilityRadius: clampedRadius,
            unlockedPockets: unlockedPockets,
            excludedPlaceIDs: excludedPlaceIDs,
            excludedFallbackSpots: excludedFallbackSpots,
            recentlyPassedKeys: recentlyPassedKeys,
            targetCount: 18,
            preferFrontierMix: true, preferredTravel: preferredTravel
        )

        return DiscoveryBatch(
            candidates: candidates,
            expandedFromTapMeters: nil,
            frontierExpanded: expanded
        )
    }

    func discoverForSpot(
        target: CLLocationCoordinate2D,
        interests: [String],
        unlockedPockets: [FogPocketSnapshot],
        excludedPlaceIDs: Set<String>,
        excludedFallbackSpots: [(name: String, coordinate: CLLocationCoordinate2D)],
        recentlyPassedKeys: Set<String>
    ) async -> DiscoveryBatch {
        let maxR = MKLocalPointsOfInterestRequest.maxRadius
        let step1Radius = min(1_500, maxR)

        // Step 1: 1-call urban fast path (~250–350 ms)
        var rawItems = await runBroadPOIProbe(center: target, radiusMeters: step1Radius)
        var densities = [estimateDensity(for: rawItems, anchor: target, probeRadiusMeters: step1Radius)]
        var expandedDistance: Double?

        var filtered = buildFinalCandidates(
            rawItems: rawItems,
            densities: densities,
            referenceCenter: target,
            mobilityRadius: step1Radius,
            unlockedPockets: unlockedPockets,
            excludedPlaceIDs: excludedPlaceIDs,
            excludedFallbackSpots: excludedFallbackSpots,
            recentlyPassedKeys: recentlyPassedKeys,
            targetCount: 10,
            preferFrontierMix: false
        )

        // Step 2: Suburban escalation if < 4 clean candidates
        if filtered.count < 4 {
            if maxR > step1Radius + 150 {
                let wider = await runBroadPOIProbe(center: target, radiusMeters: maxR)
                densities.append(estimateDensity(for: wider, anchor: target, probeRadiusMeters: maxR))
                rawItems.append(contentsOf: wider)
            }
            let phrase = fallbackQueries(for: interests).first ?? "park"
            let sem = await runSemanticSearch(query: phrase, center: target, spanMeters: 6_000, strictRegion: true)
            rawItems.append(contentsOf: sem)

            filtered = buildFinalCandidates(
                rawItems: rawItems,
                densities: densities,
                referenceCenter: target,
                mobilityRadius: 6_000,
                unlockedPockets: unlockedPockets,
                excludedPlaceIDs: excludedPlaceIDs,
                excludedFallbackSpots: excludedFallbackSpots,
                recentlyPassedKeys: recentlyPassedKeys,
                targetCount: 10,
                preferFrontierMix: false
            )
            if !filtered.isEmpty { expandedDistance = 6_000 }
        }

        // Step 3: Rural escalation (regionPriority = .default, <= 25 km post-filter)
        if filtered.count < 2 {
            let rural = await runSemanticSearch(query: "park", center: target, spanMeters: 18_000, strictRegion: false)
                .filter { distanceMeters($0.coordinate, target) <= 25_000 }
            rawItems.append(contentsOf: rural)
            filtered = buildFinalCandidates(
                rawItems: rawItems,
                densities: [ProbeDensity(anchor: target, radiusMeters: 2_600, tier: .sparseRural)],
                referenceCenter: target,
                mobilityRadius: 25_000,
                unlockedPockets: unlockedPockets,
                excludedPlaceIDs: excludedPlaceIDs,
                excludedFallbackSpots: excludedFallbackSpots,
                recentlyPassedKeys: recentlyPassedKeys,
                targetCount: 8,
                preferFrontierMix: false
            )
            if !filtered.isEmpty { expandedDistance = 18_000 }
        }

        return DiscoveryBatch(
            candidates: filtered,
            expandedFromTapMeters: expandedDistance,
            frontierExpanded: expandedDistance != nil
        )
    }

    func discoverForLiveDrop(
        center: CLLocationCoordinate2D,
        mobilityRadiusMeters: Double,
        archetypes: [ArchetypeQuery],
        interests: [String],
        unlockedPockets: [FogPocketSnapshot],
        excludedPlaceIDs: Set<String>,
        excludedFallbackSpots: [(name: String, coordinate: CLLocationCoordinate2D)],
        recentlyPassedKeys: Set<String>
    ) async -> DiscoveryBatch {
        let clamped = min(10_000, max(2_000, mobilityRadiusMeters))
        let (anchors, expanded) = selectFrontierAnchors(center: center, mobilityRadius: clamped, unlocked: unlockedPockets)
        let primaryAnchor = anchors.first ?? center
        let probeRadius = min(2_000, MKLocalPointsOfInterestRequest.maxRadius)

        var rawItems = await runBroadPOIProbe(center: primaryAnchor, radiusMeters: probeRadius)
        let densities = [estimateDensity(for: rawItems, anchor: primaryAnchor, probeRadiusMeters: probeRadius)]

        let phrase = archetypes.first?.query ?? fallbackQueries(for: interests).first ?? "coffee roaster"
        let sem = await runSemanticSearch(query: phrase, center: primaryAnchor, spanMeters: min(clamped, 6_000), strictRegion: true)
        rawItems.append(contentsOf: sem)

        let candidates = buildFinalCandidates(
            rawItems: rawItems,
            densities: densities,
            referenceCenter: center,
            mobilityRadius: clamped,
            unlockedPockets: unlockedPockets,
            excludedPlaceIDs: excludedPlaceIDs,
            excludedFallbackSpots: excludedFallbackSpots,
            recentlyPassedKeys: recentlyPassedKeys,
            targetCount: 10,
            preferFrontierMix: true
        )
        return DiscoveryBatch(candidates: candidates, expandedFromTapMeters: nil, frontierExpanded: expanded)
    }

    // MARK: Frontier Anchor Sampler (0 API calls, < 2 ms)

    private func selectFrontierAnchors(
        center: CLLocationCoordinate2D,
        mobilityRadius: Double,
        unlocked: [FogPocketSnapshot]
    ) -> ([CLLocationCoordinate2D], Bool) {
        func sampleLattice(scale: Double) -> [(coord: CLLocationCoordinate2D, dFog: Double, bearing: Double, ring: Double)] {
            let jitter = Double.random(in: 0..<30)
            var points: [(CLLocationCoordinate2D, Double, Double, Double)] = []
            for ring in [0.30, 0.58, 0.85] {
                let dist = mobilityRadius * scale * ring
                for step in 0..<12 {
                    let bearingDeg = Double(step) * 30.0 + jitter
                    let coord = offset(center, meters: dist, bearingDegrees: bearingDeg)
                    let dFog = signedDistanceToUnlocked(coord, unlocked: unlocked)
                    points.append((coord, dFog, bearingDeg, ring))
                }
            }
            return points
        }

        var lattice = sampleLattice(scale: 1.0)
        var dim = lattice.filter { $0.dFog >= 120 }
        var expanded = false

        if dim.count < 3 {
            lattice = sampleLattice(scale: 1.45)
            dim = lattice.filter { $0.dFog >= 120 }
            expanded = !unlocked.isEmpty
        }

        // If user has explored practically everything nearby, fall back cleanly to center + bearings.
        let pool = dim.isEmpty ? lattice : dim

        // Pick 2 frontier-band anchors + 1 outer leapfrog anchor separated by >= 75 degrees.
        var chosen: [(coord: CLLocationCoordinate2D, bearing: Double)] = []
        let frontierSorted = pool.sorted { lhs, rhs in
            let lScore = frontierScore(dFog: lhs.dFog, ring: lhs.ring)
            let rScore = frontierScore(dFog: rhs.dFog, ring: rhs.ring)
            return lScore > rScore
        }

        for item in frontierSorted where chosen.count < 2 {
            if chosen.allSatisfy({ angularDelta($0.bearing, item.bearing) >= 75 }) {
                chosen.append((item.coord, item.bearing))
            }
        }

        let outerSorted = pool.sorted { lhs, rhs in
            (lhs.ring * 1000 + min(lhs.dFog, 5000)) > (rhs.ring * 1000 + min(rhs.dFog, 5000))
        }
        for item in outerSorted where chosen.count < 3 {
            if chosen.allSatisfy({ angularDelta($0.bearing, item.bearing) >= 75 }) {
                chosen.append((item.coord, item.bearing))
            }
        }

        if chosen.isEmpty {
            return ([center], expanded)
        }
        return (chosen.map(\.coord), expanded)
    }

    private func frontierScore(dFog: Double, ring: Double) -> Double {
        if !dFog.isFinite {
            // 100% dim Day-1 map: favor central-to-mid ring first.
            return 100 - abs(ring - 0.45) * 80
        }
        let idealCenter = 650.0
        return max(0, 100 - abs(dFog - idealCenter) / 15.0)
    }

    // MARK: MapKit Requests with Throttle Gate & 10-Min Spatial Cache

    private func runBroadPOIProbe(center: CLLocationCoordinate2D, radiusMeters: Double) async -> [RawPOI] {
        let key = spatialKey(kind: "poi", coord: center, radius: radiusMeters, query: "broad")
        if let cached = cachedItems(for: key) { return cached }
        guard allowRequest() else { return [] }

        let request = MKLocalPointsOfInterestRequest(center: center, radius: radiusMeters)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: Self.broadExplorableCategories)

        let search = MKLocalSearch(request: request)
        do {
            let response = try await search.start()
            let mapped = await mapItems(response.mapItems, fromIconicProbe: true, matchedInterest: false)
            storeCache(mapped, for: key)
            return mapped
        } catch let err as MKError where err.code == .loadingThrottled {
            cooldownUntil = Date.now.addingTimeInterval(20)
            return []
        } catch {
            return []
        }
    }

    private func runSemanticSearch(
        query: String,
        center: CLLocationCoordinate2D,
        spanMeters: Double,
        strictRegion: Bool
    ) async -> [RawPOI] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let key = spatialKey(kind: strictRegion ? "nlq-req" : "nlq-def", coord: center, radius: spanMeters, query: trimmed.lowercased())
        if let cached = cachedItems(for: key) { return cached }
        guard allowRequest() else { return [] }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.resultTypes = .pointOfInterest
        request.region = MKCoordinateRegion(center: center, latitudinalMeters: spanMeters, longitudinalMeters: spanMeters)
        request.regionPriority = strictRegion ? .required : .default

        let search = MKLocalSearch(request: request)
        do {
            let response = try await search.start()
            let mapped = await mapItems(response.mapItems, fromIconicProbe: false, matchedInterest: true)
            storeCache(mapped, for: key)
            return mapped
        } catch let err as MKError where err.code == .loadingThrottled {
            cooldownUntil = Date.now.addingTimeInterval(20)
            return []
        } catch {
            return []
        }
    }

    private func mapItems(_ items: [MKMapItem], fromIconicProbe: Bool, matchedInterest: Bool) async -> [RawPOI] {
        // Remember live MKMapItems transiently in RAM on MainActor for instant Place Info.
        await MainActor.run {
            for item in items {
                MKMapItemHydrator.shared.remember(item)
            }
        }
        return items.compactMap { item in
            guard let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
                return nil
            }
            let coord = MKMapItemHydrator.coordinate(of: item)
            guard CLLocationCoordinate2DIsValid(coord) else { return nil }
            let cat = item.pointOfInterestCategory
            return RawPOI(
                identifier: item.identifier?.rawValue,
                alternateIdentifiers: item.alternateIdentifiers.map(\.rawValue),
                name: name,
                category: cat,
                categoryName: Self.readableCategory(cat),
                coordinate: coord,
                locality: MKMapItemHydrator.locality(of: item),
                hostDomain: Self.normalizedRootDomain(item.url),
                phoneNumber: item.phoneNumber,
                fromIconicProbe: fromIconicProbe,
                matchedInterest: matchedInterest
            )
        }
    }

    // MARK: 4-Layer Anti-Chain + 4-Layer Duplicate Filter + Final Candidate Ranking

    private func buildFinalCandidates(
        rawItems: [RawPOI],
        densities: [ProbeDensity],
        referenceCenter: CLLocationCoordinate2D,
        mobilityRadius: Double,
        unlockedPockets: [FogPocketSnapshot],
        excludedPlaceIDs: Set<String>,
        excludedFallbackSpots: [(name: String, coordinate: CLLocationCoordinate2D)],
        recentlyPassedKeys: Set<String>,
        targetCount: Int,
        preferFrontierMix: Bool, preferredTravel: Double? = nil
    ) -> [DiscoveredCandidate] {
        // 1. Deduplicate raw batch across probes (exact ID + alternateIdentifiers + 60m fuzzy)
        let deduped = deduplicate(rawItems)

        // 2. Layer 4 intra-batch repetition detector (catches regional/international chains)
        var domainCounts: [String: Int] = [:]
        var brandCounts: [String: Int] = [:]
        for item in deduped {
            if let cat = item.category, Self.civicExemptCategories.contains(cat) { continue }
            if let dom = item.hostDomain, !Self.aggregatorDomains.contains(dom),
               !dom.hasSuffix(".gov"), !dom.hasSuffix(".edu"), !dom.hasSuffix(".org") {
                domainCounts[dom, default: 0] += 1
            }
            let brand = Self.brandPrefixKey(item.name)
            if !brand.isEmpty {
                brandCounts[brand, default: 0] += 1
            }
        }

        // 3. Apply 4-layer anti-chain + active/completed exclusion
        var clean: [RawPOI] = []
        var recentlyPassedFallbacks: [RawPOI] = []

        for item in deduped {
            if isBlockedChainOrUtility(item, domainCounts: domainCounts, brandCounts: brandCounts) {
                continue
            }
            if isExcludedActiveOrCompleted(item, excludedPlaceIDs: excludedPlaceIDs, fallbackSpots: excludedFallbackSpots) {
                continue
            }
            let passKey = RecentlyPassedStore.canonicalKey(identifier: item.identifier, name: item.name, coordinate: item.coordinate)
            if recentlyPassedKeys.contains(passKey) {
                recentlyPassedFallbacks.append(item)
                continue
            }
            clean.append(item)
        }

        // Only relax recently-passed cooldown if a tiny town genuinely ran dry (never repeats completed/active!).
        if clean.count < 4 && !recentlyPassedFallbacks.isEmpty {
            clean.append(contentsOf: recentlyPassedFallbacks.prefix(4 - clean.count))
        }

        // 4. Same-brand collapse (max 1 branch per normalized brand in final batch)
        var seenBrands: Set<String> = []
        var scored: [(poi: RawPOI, score: Double, isExplored: Bool, isIconic: Bool, density: ProbeDensity, dist: Double)] = []
        for item in clean {
            let brand = Self.brandPrefixKey(item.name)
            let isCivic = item.category.map { Self.civicExemptCategories.contains($0) } ?? false
            if !isCivic && !brand.isEmpty && seenBrands.contains(brand) {
                continue
            }
            if !isCivic && !brand.isEmpty { seenBrands.insert(brand) }

            let dist = distanceMeters(item.coordinate, referenceCenter)
            let dFog = signedDistanceToUnlocked(item.coordinate, unlocked: unlockedPockets)
            let isExplored = dFog <= 0
            let isIconic = item.category.map { Self.iconicCategories.contains($0) } ?? false
            let density = nearestDensity(for: item.coordinate, densities: densities)

            var s = 0.0
            // Soft frontier preference (not a hard ban on explored areas!)
            if !isExplored {
                s += 24
                if dFog.isFinite && dFog <= density.radiusMeters * 3.0 {
                    s += 8
                }
            } else {
                s += 10
            }
            if item.matchedInterest { s += 28 }
            if isIconic { s += 20 }
            if let dom = item.hostDomain, !Self.aggregatorDomains.contains(dom) { s += 10 }
            let ratio = dist / max(mobilityRadius, 1)
            if let preferredTravel {
                s += 24 / (1 + dist / max(1, preferredTravel))
            } else if ratio >= 0.12 && ratio <= 0.85 { s += 14 }
            scored.append((item, s, isExplored, isIconic, density, dist))
        }

        scored.sort { $0.score > $1.score }

        // 5. Diversity-constrained greedy selection (spacing + category cap + soft explored-area cap)
        var selected: [(poi: RawPOI, isExplored: Bool, isIconic: Bool, density: ProbeDensity, dist: Double)] = []
        var categoryCounts: [String: Int] = [:]
        var exploredSelected = 0
        let maxExploredWhenDimAvailable = preferFrontierMix ? max(3, targetCount / 4) : targetCount

        for entry in scored where selected.count < targetCount {
            if categoryCounts[entry.poi.categoryName, default: 0] >= 4 { continue }
            if entry.isExplored && exploredSelected >= maxExploredWhenDimAvailable && scored.contains(where: { !$0.isExplored }) {
                continue
            }
            let minSpacing = max(160.0, min(600.0, entry.density.radiusMeters * 0.65))
            let tooClose = selected.contains { distanceMeters($0.poi.coordinate, entry.poi.coordinate) < minSpacing }
            if tooClose && scored.count > targetCount { continue }

            selected.append((entry.poi, entry.isExplored, entry.isIconic, entry.density, entry.dist))
            categoryCounts[entry.poi.categoryName, default: 0] += 1
            if entry.isExplored { exploredSelected += 1 }
        }

        return selected.enumerated().map { idx, entry in
            DiscoveredCandidate(
                pid: "p\(idx)",
                mapItemIdentifier: entry.poi.identifier,
                alternateIdentifiers: entry.poi.alternateIdentifiers,
                name: entry.poi.name,
                category: entry.poi.categoryName,
                coordinate: entry.poi.coordinate,
                locality: entry.poi.locality,
                distanceMeters: entry.dist.rounded(),
                isExploredArea: entry.isExplored,
                isIconicCandidate: entry.isIconic,
                densityTier: entry.density.tier,
                localDensityRadiusMeters: entry.density.radiusMeters,
                domain: entry.poi.hostDomain
            )
        }
    }

    // MARK: Zero-Extra-Call Exact Local POI Density (with 8-Octant Coastline Correction)

    private func estimateDensity(
        for items: [RawPOI],
        anchor: CLLocationCoordinate2D,
        probeRadiusMeters: Double
    ) -> ProbeDensity {
        let deduped = deduplicate(items)
        let n = deduped.count
        let radiusKm = max(0.5, probeRadiusMeters / 1000.0)

        let lambda: Double
        if n < 20 {
            lambda = max(Double(n), 0.5) / (.pi * radiusKm * radiusKm)
        } else {
            let distances = deduped.map { distanceMeters($0.coordinate, anchor) }.sorted()
            let k = max(1, Int(Double(n) * 0.75))
            let r75Km = max(distances[min(k - 1, distances.count - 1)], 100.0) / 1000.0

            // 8-octant coastline/lakefront correction (Chicago, SF, NYC, Seattle)
            var occupied = [Bool](repeating: false, count: 8)
            for item in deduped {
                let b = bearingDegrees(from: anchor, to: item.coordinate)
                let octant = Int((b / 45.0).rounded(.down)) % 8
                occupied[octant] = true
            }
            let maxEmptyRun = Self.longestCircularFalseRun(occupied)
            let occupiedCount = occupied.filter { $0 }.count
            let alpha = maxEmptyRun >= 3 ? max(0.5, Double(occupiedCount) / 8.0) : 1.0

            lambda = Double(k) / (alpha * .pi * r75Km * r75Km)
        }

        let rawRadius = 1000.0 * sqrt(5.5 / (.pi * max(lambda, 0.05)))
        let clamped = min(3_000.0, max(110.0, (rawRadius / 10.0).rounded() * 10.0))

        let tier: DensityTier
        switch clamped {
        case ..<180: tier = .urbanCore
        case ..<650: tier = .midUrban
        case ..<1_800: tier = .suburban
        default: tier = .sparseRural
        }
        return ProbeDensity(anchor: anchor, radiusMeters: clamped, tier: tier)
    }

    private func nearestDensity(for coord: CLLocationCoordinate2D, densities: [ProbeDensity]) -> ProbeDensity {
        densities.min(by: { distanceMeters($0.anchor, coord) < distanceMeters($1.anchor, coord) })
            ?? ProbeDensity(anchor: coord, radiusMeters: 300, tier: .midUrban)
    }

    // MARK: Deduplication & Anti-Chain Helpers

    private func deduplicate(_ items: [RawPOI]) -> [RawPOI] {
        var seenIDs: Set<String> = []
        var result: [RawPOI] = []
        for item in items {
            let ids = ([item.identifier].compactMap { $0 }) + item.alternateIdentifiers
            if !ids.isEmpty && ids.contains(where: { seenIDs.contains($0) }) {
                continue
            }
            let fuzzyDup = result.contains { existing in
                let d = distanceMeters(existing.coordinate, item.coordinate)
                if d <= 60 && Self.normalizedName(existing.name) == Self.normalizedName(item.name) {
                    return true
                }
                if let p1 = existing.phoneNumber, let p2 = item.phoneNumber, !p1.isEmpty, p1 == p2, d <= 150 {
                    return true
                }
                return false
            }
            if fuzzyDup { continue }
            for id in ids { seenIDs.insert(id) }
            result.append(item)
        }
        return result
    }

    private func isExcludedActiveOrCompleted(
        _ item: RawPOI,
        excludedPlaceIDs: Set<String>,
        fallbackSpots: [(name: String, coordinate: CLLocationCoordinate2D)]
    ) -> Bool {
        if let id = item.identifier, excludedPlaceIDs.contains(id) { return true }
        if item.alternateIdentifiers.contains(where: { excludedPlaceIDs.contains($0) }) { return true }
        let norm = Self.normalizedName(item.name)
        return fallbackSpots.contains { spot in
            distanceMeters(spot.coordinate, item.coordinate) <= 40 && Self.normalizedName(spot.name) == norm
        }
    }

    private func isBlockedChainOrUtility(
        _ item: RawPOI,
        domainCounts: [String: Int],
        brandCounts: [String: Int]
    ) -> Bool {
        // Layer 1: Category guard
        if let cat = item.category, Self.blockedCategories.contains(cat) { return true }

        // Layer 2: Corporate root domain blocklist (highest precision)
        if let domain = item.hostDomain, Self.blockedChainDomains.contains(domain) { return true }

        // Layer 3: Collision-guarded normalized chain name dictionary
        let norm = Self.normalizedName(item.name)
        let isCivic = item.category.map { Self.civicExemptCategories.contains($0) } ?? false
        if !isCivic {
            if Self.unambiguousChainNames.contains(norm) { return true }
            if Self.unambiguousChainNames.contains(where: { norm.hasPrefix($0 + " ") }) { return true }
            if Self.ambiguousChainNames.contains(norm) { return true }
        }

        // Layer 4: Intra-batch regional/international chain repetition
        if !isCivic {
            if let dom = item.hostDomain, (domainCounts[dom] ?? 0) >= 3 { return true }
            let brand = Self.brandPrefixKey(item.name)
            if !brand.isEmpty && (brandCounts[brand] ?? 0) >= 4 { return true }
        }
        return false
    }

    // MARK: Throttle & Cache Internals

    private func allowRequest() -> Bool {
        let now = Date.now
        if let cooldownUntil, now < cooldownUntil { return false }
        let windowStart = now.addingTimeInterval(-60)
        requestTimestamps.removeAll { $0 < windowStart }
        guard requestTimestamps.count < maxRequestsPerMinute else { return false }
        requestTimestamps.append(now)
        return true
    }

    private func cachedItems(for key: String) -> [RawPOI]? {
        guard let entry = spatialCache[key],
              Date.now.timeIntervalSince(entry.storedAt) < cacheTTL else {
            spatialCache[key] = nil
            return nil
        }
        return entry.items
    }

    private func storeCache(_ items: [RawPOI], for key: String) {
        if spatialCache.count >= maxCacheEntries {
            let oldestKey = spatialCache.min(by: { $0.value.storedAt < $1.value.storedAt })?.key
            if let oldestKey { spatialCache[oldestKey] = nil }
        }
        spatialCache[key] = CacheEntry(items: items, storedAt: .now)
    }

    private func spatialKey(kind: String, coord: CLLocationCoordinate2D, radius: Double, query: String) -> String {
        let latQ = Int((coord.latitude * 250).rounded()) // ~440 m buckets
        let lonQ = Int((coord.longitude * 250).rounded())
        let rBucket = Int((radius / 500).rounded())
        return "\(kind):\(latQ),\(lonQ):\(rBucket):\(query)"
    }

    // MARK: Geometry & String Utilities

    private func signedDistanceToUnlocked(_ coord: CLLocationCoordinate2D, unlocked: [FogPocketSnapshot]) -> Double {
        guard !unlocked.isEmpty else { return .infinity }
        var best = Double.infinity
        for pocket in unlocked {
            let c = CLLocationCoordinate2D(latitude: pocket.latitude, longitude: pocket.longitude)
            let d = distanceMeters(coord, c) - pocket.radiusMeters
            if d < best { best = d }
        }
        return best
    }

    private func distanceMeters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    private func offset(_ origin: CLLocationCoordinate2D, meters: Double, bearingDegrees: Double) -> CLLocationCoordinate2D {
        let earthR = 6_371_000.0
        let ang = meters / earthR
        let brng = bearingDegrees * .pi / 180
        let lat1 = origin.latitude * .pi / 180
        let lon1 = origin.longitude * .pi / 180
        let lat2 = asin(sin(lat1) * cos(ang) + cos(lat1) * sin(ang) * cos(brng))
        let lon2 = lon1 + atan2(sin(brng) * sin(ang) * cos(lat1), cos(ang) - sin(lat1) * sin(lat2))
        return CLLocationCoordinate2D(latitude: lat2 * 180 / .pi, longitude: lon2 * 180 / .pi)
    }

    private func bearingDegrees(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let deg = atan2(y, x) * 180 / .pi
        return (deg + 360).truncatingRemainder(dividingBy: 360)
    }

    private func angularDelta(_ a: Double, _ b: Double) -> Double {
        let diff = abs(a - b).truncatingRemainder(dividingBy: 360)
        return min(diff, 360 - diff)
    }

    private static func longestCircularFalseRun(_ flags: [Bool]) -> Int {
        guard !flags.isEmpty else { return 0 }
        let doubled = flags + flags
        var best = 0
        var cur = 0
        for flag in doubled {
            if !flag {
                cur += 1
                best = max(best, cur)
            } else {
                cur = 0
            }
        }
        return min(best, flags.count)
    }

    private func fallbackQueries(for interests: [String]) -> [String] {
        var queries: [String] = []
        for interest in interests {
            let lower = interest.lowercased()
            if lower.contains("cafe") || lower.contains("food") { queries.append("coffee roaster") }
            else if lower.contains("park") || lower.contains("trail") { queries.append("botanical garden") }
            else if lower.contains("art") || lower.contains("landmark") { queries.append("art gallery") }
            else if lower.contains("shop") || lower.contains("market") { queries.append("independent bookstore") }
            else if lower.contains("music") || lower.contains("energy") { queries.append("live music") }
            else if lower.contains("quiet") || lower.contains("hidden") { queries.append("tea house") }
            else if lower.contains("cuisine") { queries.append("bakery") }
            else if lower.contains("spontaneous") || lower.contains("offbeat") { queries.append("record store") }
        }
        if queries.isEmpty {
            return ["coffee roaster", "independent bookstore", "botanical garden"]
        }
        return Array(NSOrderedSet(array: queries).compactMap { $0 as? String })
    }

    private static func normalizedName(_ raw: String) -> String {
        let folded = raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let cleaned = folded.replacingOccurrences(of: #"(#\d+|store\s*\d+)$"#, with: "", options: .regularExpression)
        let kept = cleaned.map { $0.isLetter || $0.isNumber || $0.isWhitespace ? $0 : " " }
        return String(kept).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func brandPrefixKey(_ raw: String) -> String {
        let tokens = normalizedName(raw).split(separator: " ")
        guard !tokens.isEmpty else { return "" }
        return tokens.prefix(2).joined(separator: " ")
    }

    private static func normalizedRootDomain(_ url: URL?) -> String? {
        guard var host = url?.host?.lowercased() else { return nil }
        for prefix in ["www.", "locations.", "stores.", "order.", "local.", "m."] where host.hasPrefix(prefix) {
            host = String(host.dropFirst(prefix.count))
        }
        let parts = host.split(separator: ".")
        guard parts.count >= 2 else { return host }
        return parts.suffix(2).joined(separator: ".")
    }

    private static func readableCategory(_ category: MKPointOfInterestCategory?) -> String {
        guard let category else { return "place" }
        let raw = category.rawValue.replacingOccurrences(of: "MKPOICategory", with: "")
        return raw.isEmpty ? "place" : raw.lowercased()
    }

    // MARK: Corporate Chain & Aggregator Blocklists

    private static let aggregatorDomains: Set<String> = [
        "instagram.com", "facebook.com", "yelp.com", "linktr.ee",
        "square.site", "toasttab.com", "wixsite.com", "squarespace.com",
        "opentable.com", "resy.com", "google.com"
    ]

    private static let blockedChainDomains: Set<String> = [
        "starbucks.com", "mcdonalds.com", "walmart.com", "target.com", "subway.com",
        "dunkindonuts.com", "walgreens.com", "cvs.com", "chipotle.com", "panerabread.com",
        "7-eleven.com", "circlek.com", "costco.com", "kroger.com", "bestbuy.com",
        "homedepot.com", "lowes.com", "dollargeneral.com", "dollartree.com", "barnesandnoble.com",
        "planetfitness.com", "amctheatres.com", "burgerking.com", "wendys.com", "tacobell.com",
        "kfc.com", "popeyes.com", "chick-fil-a.com", "dominos.com", "pizzahut.com",
        "papajohns.com", "littlecaesars.com", "fiveguys.com", "jimmyjohns.com", "jerseymikes.com",
        "pandaexpress.com", "olivegarden.com", "applebees.com", "chilis.com", "ihop.com",
        "dennys.com", "wafflehouse.com", "arbys.com", "sonicdrivein.com", "dairyqueen.com",
        "baskinrobbins.com", "krispykreme.com", "timhortons.com", "dutchbros.com", "cariboucoffee.com",
        "peets.com", "pret.com", "wholefoodsmarket.com", "traderjoes.com", "aldi.us",
        "safeway.com", "publix.com", "meijer.com", "samsclub.com", "ikea.com",
        "tjmaxx.com", "marshalls.com", "rossstores.com", "kohls.com", "macys.com",
        "nordstrom.com", "sephora.com", "ulta.com", "gamestop.com", "petco.com",
        "petsmart.com", "autozone.com", "oreillyauto.com", "advanceautoparts.com",
        "shell.com", "chevron.com", "exxon.com", "bp.com", "mobil.com", "speedway.com",
        "chase.com", "bankofamerica.com", "wellsfargo.com", "citibank.com", "usbank.com",
        "fedex.com", "ups.com", "usps.com", "t-mobile.com", "verizon.com", "att.com"
    ]

    private static let unambiguousChainNames: Set<String> = [
        "starbucks", "mcdonalds", "walmart", "walmart supercenter", "walmart neighborhood market",
        "dunkin", "dunkin donuts", "walgreens", "cvs", "cvs pharmacy", "chipotle",
        "chipotle mexican grill", "panera bread", "7 eleven", "circle k", "costco",
        "costco wholesale", "kroger", "best buy", "the home depot", "home depot", "lowes",
        "dollar general", "dollar tree", "family dollar", "barnes noble", "planet fitness",
        "burger king", "wendys", "taco bell", "kfc", "popeyes", "chick fil a", "dominos pizza",
        "pizza hut", "papa johns", "little caesars", "five guys", "jimmy johns", "jersey mikes",
        "panda express", "olive garden", "applebees", "chilis", "ihop", "dennys", "waffle house",
        "arbys", "dairy queen", "baskin robbins", "krispy kreme", "tim hortons", "dutch bros",
        "caribou coffee", "peets coffee", "whole foods market", "aldi", "safeway", "publix",
        "sams club", "tj maxx", "marshalls", "kohls", "macys", "autozone", "speedway",
        "wingstop", "raising canes", "culvers", "whataburger", "in n out burger", "shake shack",
        "sweetgreen", "cava", "noodles company", "qdoba", "moes southwest grill", "potbelly",
        "firehouse subs", "auntie annes", "cinnabon", "jamba", "smoothie king", "tropical smoothie cafe",
        "buffalo wild wings", "red lobster", "outback steakhouse", "texas roadhouse", "cheesecake factory",
        "pf changs", "cracker barrel", "bob evans", "perkins", "golden corral", "sizzler"
    ]

    private static let ambiguousChainNames: Set<String> = [
        "target", "subway", "shell", "chase", "gap", "sonic", "coach"
    ]
}
