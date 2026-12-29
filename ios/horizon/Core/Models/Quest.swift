//
//  Quest.swift
//  horizon
//
//  Clean-slate Hybrid Normalized SwiftData model for Sidequests.
//  Single source of truth for street fog pockets, Apple Photos memory pins,
//  US/Global regional %, derived boldness progression, and Logbook history.
//
//  CloudKit invariants:
//  - Every stored property is optional or carries an inline default.
//  - No @Attribute(.unique) constraints.
//  - Relationships are optional on both sides with explicit inverse & sortOrder.
//  - Predicate-filtered fields are flattened primitives (iOS 18 #Predicate).
//  - Attachment 6 hygiene: persist only exempt MKMapItem.Identifier.rawValue
//    plus minimal first-party offline memory labels and open-data geo codes.
//

import CoreLocation
import Foundation
import SwiftData

@Model
final class Quest {
    // MARK: Identity & Timestamps
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    // MARK: Core Sidequest Content
    var title: String = ""
    var actionDescription: String = ""
    var whyHere: String = ""
    var estimatedActivityMinutes: Int = 30
    var categories: [String] = []

    // MARK: Flattened Predicate-Friendly Primitives
    var statusRaw: String = QuestStatus.available.rawValue
    var boldnessTierRaw: String = BoldnessTier.spontaneous.rawValue
    var boldnessScore: Double = 2.5
    var discoveryKindRaw: String = DiscoveryKind.personal.rawValue
    var originRaw: String = QuestOrigin.area.rawValue
    var areaKey: String = ""
    var curatedAt: Date = Date()

    // MARK: Limited-Time Live Drops (3h–24h)
    var expiresAt: Date?
    var liveReason: String?

    // MARK: Place Reference & Offline Geo-Tags (Attachment 6 Safe)
    var mkMapItemIdentifier: String?
    var placeDisplayName: String = ""
    var locality: String?
    var latitude: Double = 0
    var longitude: Double = 0
    var distanceMiles: Double?

    // Derived offline from bundled open-data polygons (<1 ms)
    var admin1Code: String?      // e.g. "US-IL"
    var macroRegionCode: String? // e.g. "US-MW"
    var countryCode: String?     // e.g. "US", "JP"

    // MARK: Variable Unlock Footprint
    var unlockScaleRaw: String = UnlockScale.neighborhood.rawValue
    var unlockRadiusMeters: Double = 250.0
    var unlockSeed: Double = 1.0

    // MARK: Media (Hybrid Normalized)
    /// Tiny inline cover thumbnail (~12–20 KB, max 200 px JPEG) so rendering
    /// hundreds of Apple Photos–style map pins needs 1 query & zero faults.
    var coverThumbnailData: Data?

    /// Full-resolution journal photos stored as 1 CKAsset per child record.
    @Relationship(deleteRule: .cascade, inverse: \QuestPhoto.quest)
    var photos: [QuestPhoto]? = []

    // MARK: Lifecycle & Memory
    var acceptedAt: Date?
    var completedAt: Date?
    var journalEntry: String?
    /// Optional 1-tap completion feedback: 1 = Easygoing, 2 = Just right, 3 = Bold
    var perceivedBoldnessRaw: Int?

    init(
        id: UUID = UUID(),
        title: String,
        actionDescription: String,
        whyHere: String = "",
        estimatedActivityMinutes: Int = 30,
        categories: [String] = [],
        status: QuestStatus = .available,
        boldnessTier: BoldnessTier = .spontaneous,
        boldnessScore: Double = 2.5,
        discoveryKind: DiscoveryKind = .personal,
        origin: QuestOrigin = .area,
        areaKey: String = "",
        curatedAt: Date = .now,
        expiresAt: Date? = nil,
        liveReason: String? = nil,
        mkMapItemIdentifier: String? = nil,
        placeDisplayName: String,
        locality: String? = nil,
        latitude: Double,
        longitude: Double,
        distanceMiles: Double? = nil,
        admin1Code: String? = nil,
        macroRegionCode: String? = nil,
        countryCode: String? = nil,
        unlockScale: UnlockScale = .neighborhood,
        unlockRadiusMeters: Double = 250.0,
        unlockSeed: Double? = nil
    ) {
        self.id = id
        self.createdAt = .now
        self.updatedAt = .now
        self.title = title
        self.actionDescription = actionDescription
        self.whyHere = whyHere
        self.estimatedActivityMinutes = estimatedActivityMinutes
        self.categories = categories
        self.statusRaw = status.rawValue
        self.boldnessTierRaw = boldnessTier.rawValue
        self.boldnessScore = boldnessScore
        self.discoveryKindRaw = discoveryKind.rawValue
        self.originRaw = origin.rawValue
        self.areaKey = areaKey
        self.curatedAt = curatedAt
        self.expiresAt = expiresAt
        self.liveReason = liveReason
        self.mkMapItemIdentifier = mkMapItemIdentifier
        self.placeDisplayName = placeDisplayName
        self.locality = locality
        self.latitude = latitude
        self.longitude = longitude
        self.distanceMiles = distanceMiles
        self.admin1Code = admin1Code
        self.macroRegionCode = macroRegionCode
        self.countryCode = countryCode
        self.unlockScaleRaw = unlockScale.rawValue
        self.unlockRadiusMeters = unlockRadiusMeters
        self.unlockSeed = unlockSeed ?? Self.stableSeed(lat: latitude, lon: longitude)
    }

    // MARK: Typed Enum Accessors

    var status: QuestStatus {
        get { QuestStatus(rawValue: statusRaw) ?? .available }
        set { statusRaw = newValue.rawValue }
    }

    var boldnessTier: BoldnessTier {
        get { BoldnessTier(rawValue: boldnessTierRaw) ?? .spontaneous }
        set { boldnessTierRaw = newValue.rawValue }
    }

    var discoveryKind: DiscoveryKind {
        get { DiscoveryKind(rawValue: discoveryKindRaw) ?? .personal }
        set { discoveryKindRaw = newValue.rawValue }
    }

    var origin: QuestOrigin {
        get { QuestOrigin(rawValue: originRaw) ?? .area }
        set { originRaw = newValue.rawValue }
    }

    var unlockScale: UnlockScale {
        get { UnlockScale(rawValue: unlockScaleRaw) ?? .neighborhood }
        set { unlockScaleRaw = newValue.rawValue }
    }

    var perceivedBoldness: PerceivedBoldness? {
        get { perceivedBoldnessRaw.flatMap(PerceivedBoldness.init(rawValue:)) }
        set { perceivedBoldnessRaw = newValue?.rawValue }
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var isLiveDrop: Bool {
        discoveryKind == .liveDrop || origin == .liveDrop
    }

    var isExpired: Bool {
        guard let expiresAt, status != .completed else { return false }
        return expiresAt <= .now
    }

    /// Deterministically sorted journal photos (CloudKit relationships are unordered).
    var orderedPhotos: [QuestPhoto] {
        (photos ?? []).sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.createdAt < rhs.createdAt
        }
    }

    // MARK: Multi-Active Status Transitions

    /// Pins this Sidequest onto the map without deactivating other active Sidequests.
    func pinToMap() {
        status = .active
        acceptedAt = .now
        updatedAt = .now
    }

    /// Returns an active Sidequest back to available (e.g. Undo toast or remove from map).
    func unpin() {
        status = .available
        acceptedAt = nil
        updatedAt = .now
    }

    /// Completes the Sidequest into Logbook and triggers map unlock.
    func markCompleted(
        journal: String?,
        perceived: PerceivedBoldness?,
        fullResolutionPhotos: [Data],
        coverThumbnail: Data?,
        in context: ModelContext
    ) {
        // Clear any prior draft photos just in case.
        for existing in orderedPhotos {
            context.delete(existing)
        }
        var created: [QuestPhoto] = []
        for (idx, bytes) in fullResolutionPhotos.enumerated() {
            let photo = QuestPhoto(sortOrder: idx, imageData: bytes, quest: self)
            context.insert(photo)
            created.append(photo)
        }
        self.photos = created
        self.coverThumbnailData = coverThumbnail
        self.journalEntry = journal
        self.perceivedBoldness = perceived
        self.completedAt = .now
        self.status = .completed
        self.updatedAt = .now
    }

    // MARK: Logbook Photo Edits

    func addJournalPhoto(_ fullResolutionData: Data, coverThumbnail: Data?, in context: ModelContext) {
        let nextOrder = (orderedPhotos.last?.sortOrder ?? -1) + 1
        let photo = QuestPhoto(sortOrder: nextOrder, imageData: fullResolutionData, quest: self)
        context.insert(photo)
        var current = photos ?? []
        current.append(photo)
        photos = current
        if coverThumbnailData == nil, let coverThumbnail {
            coverThumbnailData = coverThumbnail
        }
        updatedAt = .now
    }

    func removeJournalPhoto(_ photo: QuestPhoto, newCoverThumbnail: Data?, in context: ModelContext) {
        photos?.removeAll { $0.id == photo.id }
        context.delete(photo)
        let remaining = orderedPhotos
        for (idx, item) in remaining.enumerated() {
            item.sortOrder = idx
        }
        coverThumbnailData = newCoverThumbnail
        updatedAt = .now
    }

    func updateJournalEntry(_ text: String?) {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        journalEntry = (trimmed?.isEmpty == true) ? nil : trimmed
        updatedAt = .now
    }

    static func stableSeed(lat: Double, lon: Double) -> Double {
        let mixed = abs(sin(lat * 12.9898 + lon * 78.233) * 43758.5453)
        return (mixed - floor(mixed)) * 6.2831853
    }
}

// MARK: - Domain Enums

enum QuestStatus: String, Codable, CaseIterable, Sendable {
    case available
    case active
    case completed
}

enum BoldnessTier: String, Codable, CaseIterable, Sendable {
    case chill
    case spontaneous
    case adventurous
}

enum DiscoveryKind: String, Codable, CaseIterable, Sendable {
    case iconic    // MUST-SEE local landmark / park / museum / institution
    case personal  // FOR YOU tailored to user tastes & boldness
    case liveDrop  // LIVE time-limited drop (3h–24h)
}

enum QuestOrigin: String, Codable, CaseIterable, Sendable {
    case area      // curated 6-card batch (Explore tab or Map "Explore this area")
    case spot      // legacy targeted quest, retained for existing pins and memories
    case liveDrop  // daily auto-surfaced Live Drop
}

enum UnlockScale: String, Codable, CaseIterable, Sendable {
    case micro        // intimate single spot (~0.75x density baseline)
    case neighborhood // medium stroll / park / museum (~1.0x)
    case landmark     // wide expedition / major icon (~1.35x)
}

enum PerceivedBoldness: Int, Codable, CaseIterable, Sendable {
    case easygoing = 1
    case justRight = 2
    case bold = 3
}
