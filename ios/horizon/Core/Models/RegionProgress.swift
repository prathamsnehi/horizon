//
//  RegionProgress.swift
//  horizon
//
//  Spatial-breadth + hierarchical exploration progress engine across US States
//  (Admin-1), 4 Official US Census Regions (Macro-Region), and World Countries
//  (Admin-0). Rewards spreading out across real neighborhoods/states while
//  preventing single-block completions from inflating regional scores.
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
    let latitude: Double
    let longitude: Double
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
    /// Cosine-corrected spatial grid key (`cellDeg` in degrees of latitude).
    private static func spatialCellKey(lat: Double, lon: Double, cellDeg: Double) -> String {
        let cosLat = max(0.25, cos(lat * .pi / 180.0))
        let gx = Int(floor(lat / cellDeg))
        let gy = Int(floor(lon / (cellDeg / cosLat)))
        return "\(gx):\(gy)"
    }

    private static func cellCredits(from countsByCell: [String: Int]) -> Double {
        countsByCell.values.reduce(0.0) { acc, count in
            acc + min(3.0, sqrt(Double(max(0, count))))
        }
    }

    static func aggregate(_ records: [CompletedGeoRecord]) -> [String: RegionProgressValue] {
        var stateCounts: [String: Int] = [:]
        var stateCells: [String: [String: Int]] = [:]

        var regionCounts: [String: Int] = [:]
        var regionStates: [String: Set<String>] = [:]

        var countryCounts: [String: Int] = [:]
        var countryCells: [String: [String: Int]] = [:]
        var usTaggedStates: Set<String> = []

        for rec in records {
            if let state = rec.admin1Code, !state.isEmpty {
                stateCounts[state, default: 0] += 1
                let cell = spatialCellKey(lat: rec.latitude, lon: rec.longitude, cellDeg: 0.0315) // ~3.5 km
                stateCells[state, default: [:]][cell, default: 0] += 1
                if rec.countryCode?.uppercased() == "US" || state.uppercased().hasPrefix("US-") {
                    usTaggedStates.insert(state)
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
                let cell = spatialCellKey(lat: rec.latitude, lon: rec.longitude, cellDeg: 0.108) // ~12 km
                countryCells[country, default: [:]][cell, default: 0] += 1
            }
        }

        var result: [String: RegionProgressValue] = [:]

        // 1. US States (~3.5 km spatial cells, target 30 credits, exponent 0.90)
        for (id, count) in stateCounts {
            let cells = stateCells[id] ?? [:]
            let credits = cellCredits(from: cells)
            let p = min(1.0, pow(credits / 30.0, 0.90))
            result[id] = RegionProgressValue(
                regionID: id,
                level: .admin1,
                questCount: count,
                distinctSubAreas: max(1, cells.count),
                progress: p
            )
        }

        // 2. US Census Regions (hierarchical rollup from constituent states / 6.0)
        for (id, count) in regionCounts {
            let states = regionStates[id] ?? []
            let stateProgressSum = states.reduce(0.0) { $0 + (result[$1]?.progress ?? 0) }
            let p: Double
            if stateProgressSum > 0 {
                p = min(1.0, stateProgressSum / 6.0)
            } else {
                p = min(1.0, pow(Double(count) / 180.0, 0.90))
            }
            result[id] = RegionProgressValue(
                regionID: id,
                level: .macroRegion,
                questCount: count,
                distinctSubAreas: max(1, states.count),
                progress: p
            )
        }

        // 3. World Countries (US rolls up hierarchically across all US states / 20.0;
        //    non-US countries use ~12 km spatial cells with target 24 credits)
        for (id, count) in countryCounts {
            if id == "US" {
                let allUSProgressSum = usTaggedStates.reduce(0.0) { $0 + (result[$1]?.progress ?? 0) }
                let p: Double
                if allUSProgressSum > 0 {
                    p = min(1.0, allUSProgressSum / 20.0)
                } else {
                    let credits = cellCredits(from: countryCells[id] ?? [:])
                    p = min(1.0, pow(credits / 120.0, 0.90))
                }
                result[id] = RegionProgressValue(
                    regionID: id,
                    level: .country,
                    questCount: count,
                    distinctSubAreas: max(1, usTaggedStates.count),
                    progress: p
                )
            } else {
                let cells = countryCells[id] ?? [:]
                let credits = cellCredits(from: cells)
                let p = min(1.0, pow(credits / 24.0, 0.90))
                result[id] = RegionProgressValue(
                    regionID: id,
                    level: .country,
                    questCount: count,
                    distinctSubAreas: max(1, cells.count),
                    progress: p
                )
            }
        }

        return result
    }
}
