//
//  BoldnessProgression.swift
//  horizon
//
//  Pure, deterministic adaptive boldness & local taste summary engine.
//  Derives effective boldness from append-only completed Sidequests so
//  multi-device CloudKit sync is commutative, idempotent, and self-healing.
//

import Foundation

struct BoldnessState: Equatable, Sendable {
    let baseline: Int          // 1...5
    let effective: Double      // 1.0...5.0

    var roundedTier: BoldnessTier {
        switch effective {
        case ..<2.2: .chill
        case ..<3.6: .spontaneous
        default: .adventurous
        }
    }
}

struct CompletedBoldnessRecord: Equatable, Sendable {
    let tier: BoldnessTier
    let score: Double
    let perceived: PerceivedBoldness?
    let completedAt: Date
    let categories: [String]
    let distanceMiles: Double?
}

struct LocalTasteSummary: Equatable, Codable, Sendable {
    let topCategories: [String]
    let preferredTravelMeters: Double?
    let avgPerceivedBoldness: Double?

    var isEmpty: Bool {
        topCategories.isEmpty && preferredTravelMeters == nil && avgPerceivedBoldness == nil
    }
}

enum BoldnessProgression {
    static func evaluate(
        baseline: Int,
        manualOverride: Int?,
        manualOverrideAt: Date?,
        completed: [CompletedBoldnessRecord]
    ) -> BoldnessState {
        let clampedBaseline = min(5, max(1, baseline))
        let startLevel = Double(min(5, max(1, manualOverride ?? clampedBaseline)))

        // Only count completions after an explicit manual reset/override.
        let relevant = completed
            .filter { record in
                guard let overrideDate = manualOverrideAt else { return true }
                return record.completedAt >= overrideDate
            }
            .sorted { $0.completedAt < $1.completedAt }

        var level = startLevel
        for record in relevant {
            let baseDelta: Double
            switch record.tier {
            case .chill: baseDelta = 0.03
            case .spontaneous: baseDelta = 0.09
            case .adventurous: baseDelta = 0.18
            }

            // Optional 1-tap perceived feedback calibrates how hard it truly felt.
            let multiplier: Double
            switch record.perceived {
            case .easygoing: multiplier = 1.45
            case .justRight, nil: multiplier = 1.0
            case .bold: multiplier = 0.45
            }

            level = min(5.0, max(1.0, level + baseDelta * multiplier))
        }

        // Round cleanly to 2 decimals for stable equality & wire payloads.
        let normalized = (level * 100).rounded() / 100
        return BoldnessState(baseline: clampedBaseline, effective: normalized)
    }

    /// Zero-AI deterministic taste digest (works on 100% of iPhones, zero hallucination).
    static func buildTasteSummary(from completed: [CompletedBoldnessRecord]) -> LocalTasteSummary? {
        guard !completed.isEmpty else { return nil }

        var counts: [String: Int] = [:]
        for record in completed {
            for raw in record.categories {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                counts[trimmed, default: 0] += 1
            }
        }
        let topCategories = counts
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.key < rhs.key
            }
            .prefix(5)
            .map(\.key)

        let distances = completed.compactMap(\.distanceMiles).filter { $0 > 0 }
        let preferredMeters: Double?
        if !distances.isEmpty {
            let avgMiles = distances.reduce(0, +) / Double(distances.count)
            preferredMeters = (avgMiles * 1_609.344).rounded()
        } else {
            preferredMeters = nil
        }

        let perceived = completed.compactMap { $0.perceived?.rawValue }
        let avgPerceived: Double?
        if !perceived.isEmpty {
            let rawAvg = Double(perceived.reduce(0, +)) / Double(perceived.count)
            avgPerceived = (rawAvg * 100).rounded() / 100
        } else {
            avgPerceived = nil
        }

        let summary = LocalTasteSummary(
            topCategories: topCategories,
            preferredTravelMeters: preferredMeters,
            avgPerceivedBoldness: avgPerceived
        )
        return summary.isEmpty ? nil : summary
    }
}
