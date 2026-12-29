//
//  UserProfile.swift
//  horizon
//
//  Streamlined, high-signal user preferences for world-unlock Sidequests.
//  Stores user-authored settings only—derived boldness progression is
//  computed deterministically from completed Sidequests in BoldnessProgression
//  so CloudKit LWW sync never loses or double-counts progress.
//

import CoreLocation
import Foundation
import SwiftData

@Model
final class UserProfile {
    /// Tiebreak for CloudKit singleton deduplication.
    var updatedAt: Date = Date()

    /// 8-card taste swipe selections (+ optional custom tastes from Settings).
    var interests: [String] = []

    /// Starting adventure intensity (1 = Easygoing ... 5 = Daring).
    var boldnessBaseline: Int = 2

    /// Optional explicit manual override if the user tunes boldness in Settings.
    var manualBoldnessOverride: Int?
    var manualBoldnessOverrideAt: Date?

    var budget: [BudgetLevel] = []
    var transportation: [TransportationMode] = []

    /// Default Explore Area anchor (never a lock-in; changeable anytime).
    var exploreAreaName: String = ""
    var exploreIncludesMetro: Bool = false
    var exploreLatitude: Double?
    var exploreLongitude: Double?

    /// Optional Settings-only extra context note (not asked in onboarding).
    var additionalContext: String?

    init() {}

    var exploreCoordinate: CLLocationCoordinate2D? {
        guard let exploreLatitude, let exploreLongitude else { return nil }
        return CLLocationCoordinate2D(latitude: exploreLatitude, longitude: exploreLongitude)
    }

    /// Mobility-derived default exploration radius in meters.
    var defaultMobilityRadiusMeters: Double {
        if transportation.contains(.car) || transportation.contains(.rideshare) {
            return 14_000
        }
        if transportation.contains(.publicTransport) || transportation.contains(.bike) {
            return 7_000
        }
        return 2_500
    }
}

// MARK: - Preset-Only Profile Enums

protocol ProfileOption: CaseIterable, Hashable {
    var displayName: String { get }
}

enum BudgetLevel: String, Codable, CaseIterable, Sendable {
    case free, cheap, moderate, splurge
}

enum TransportationMode: String, Codable, CaseIterable, Sendable {
    case walking, bike, publicTransport, car, rideshare
}
