//
//  RegionProgress.swift
//  horizon
//
//  Universal forgiving exploration progress engine across US States (Admin-1),
//  4 Official US Census Regions (Macro-Region), and World Countries (Admin-0).
//

import Foundation

enum RegionLevel: String, Codable, CaseIterable, Sendable {
    case country
    case macroRegion
    case admin1
}

struct RegionProgressValue: Equatable, Sendable {
    let regionID: String
    let level: RegionLevel
    let questCount: Int
    let distinctSubAreas: Int
    let progress: Double // 0.0...1.0

    var displayPercentage: Int {
        guard questCount > 0 else { return 0 }
        return max(1, min(100, Int((progress * 100).rounded())))
    }
}

struct CompletedGeoRecord: Equatable, Sendable {
    let locality: String?
    let admin1Code: String?
    let macroRegionCode: String?
    let countryCode: String?
}

enum USRegions {
    static let northeast = "US-NE"
    static let midwest = "US-MW"
    static let south = "US-S"
    static let west = "US-W"

    static let displayNames: [String: String] = [
        northeast: "Northeast",
        midwest: "Midwest",
        south: "South",
        west: "West"
    ]

    /// Deterministic O(1) mapping from US state/DC code ("US-IL" or "IL") to
    /// the 4 official US Census Regions (AK & HI belong to West; DC to South).
    static func censusRegion(for admin1Code: String?) -> String? {
        guard let raw = admin1Code?.uppercased() else { return nil }
        let normalized = raw.hasPrefix("US-") ? raw : "US-\(raw)"
        return stateToRegion[normalized]
    }

    static let stateToRegion: [String: String] = [
        // Northeast
        "US-CT": northeast, "US-ME": northeast, "US-MA": northeast,
        "US-NH": northeast, "US-NJ": northeast, "US-NY": northeast,
        "US-PA": northeast, "US-RI": northeast, "US-VT": northeast,
        // Midwest
        "US-IL": midwest, "US-IN": midwest, "US-IA": midwest,
        "US-KS": midwest, "US-MI": midwest, "US-MN": midwest,
        "US-MO": midwest, "US-NE": midwest, "US-ND": midwest,
        "US-OH": midwest, "US-SD": midwest, "US-WI": midwest,
        // South
        "US-AL": south, "US-AR": south, "US-DE": south, "US-DC": south,
        "US-FL": south, "US-GA": south, "US-KY": south, "US-LA": south,
        "US-MD": south, "US-MS": south, "US-NC": south, "US-OK": south,
        "US-SC": south, "US-TN": south, "US-TX": south, "US-VA": south,
        "US-WV": south,
        // West (AK & HI included cleanly in West)
        "US-AK": west, "US-AZ": west, "US-CA": west, "US-CO": west,
        "US-HI": west, "US-ID": west, "US-MT": west, "US-NV": west,
        "US-NM": west, "US-OR": west, "US-UT": west, "US-WA": west,
        "US-WY": west
    ]
}

enum RegionProgressEngine {
    /// Universal forgiving concave progress formula used identically across
    /// US States, US Census Regions, and World Countries.
    static func score(questCount: Int, distinctSubAreas: Int, target: Double) -> Double {
        guard questCount > 0, target > 0 else { return 0 }
        let effective = Double(questCount) + 1.5 * Double(max(0, distinctSubAreas - 1))
        return min(1.0, pow(effective / target, 0.55))
    }

    static func targetQuests(for regionID: String, level: RegionLevel) -> Double {
        switch level {
        case .admin1: 10
        case .macroRegion: 28
        case .country: regionID == "US" ? 65 : 12
        }
    }

    static func aggregate(_ records: [CompletedGeoRecord]) -> [String: RegionProgressValue] {
        var stateCounts: [String: Int] = [:]
        var stateLocalities: [String: Set<String>] = [:]

        var regionCounts: [String: Int] = [:]
        var regionStates: [String: Set<String>] = [:]

        var countryCounts: [String: Int] = [:]
        var countrySubAreas: [String: Set<String>] = [:]

        for rec in records {
            if let state = rec.admin1Code, !state.isEmpty {
                stateCounts[state, default: 0] += 1
                if let loc = rec.locality?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                   !loc.isEmpty {
                    stateLocalities[state, default: []].insert(loc)
                }
            }

            let resolvedMacro = rec.macroRegionCode ?? USRegions.censusRegion(for: rec.admin1Code)
            if let macro = resolvedMacro, !macro.isEmpty {
                regionCounts[macro, default: 0] += 1
                if let state = rec.admin1Code, !state.isEmpty {
                    regionStates[macro, default: []].insert(state)
                }
            }

            if let country = rec.countryCode?.uppercased(), !country.isEmpty {
                countryCounts[country, default: 0] += 1
                if let sub = rec.admin1Code ?? rec.locality?.lowercased(), !sub.isEmpty {
                    countrySubAreas[country, default: []].insert(sub)
                }
            }
        }

        var result: [String: RegionProgressValue] = [:]

        for (id, count) in stateCounts {
            let sub = max(1, stateLocalities[id]?.count ?? 1)
            let p = score(questCount: count, distinctSubAreas: sub, target: targetQuests(for: id, level: .admin1))
            result[id] = RegionProgressValue(regionID: id, level: .admin1, questCount: count, distinctSubAreas: sub, progress: p)
        }

        for (id, count) in regionCounts {
            let sub = max(1, regionStates[id]?.count ?? 1)
            let p = score(questCount: count, distinctSubAreas: sub, target: targetQuests(for: id, level: .macroRegion))
            result[id] = RegionProgressValue(regionID: id, level: .macroRegion, questCount: count, distinctSubAreas: sub, progress: p)
        }

        for (id, count) in countryCounts {
            let sub = max(1, countrySubAreas[id]?.count ?? 1)
            let p = score(questCount: count, distinctSubAreas: sub, target: targetQuests(for: id, level: .country))
            result[id] = RegionProgressValue(regionID: id, level: .country, questCount: count, distinctSubAreas: sub, progress: p)
        }

        return result
    }
}
