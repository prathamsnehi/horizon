//
//  AreaLabelFormatter.swift
//  horizon
//
//  Canonical compact area label formatting shared across Map, Explore,
//  and modal sheet headers so HUD pills never drift or truncate needlessly.
//

import Foundation

enum AreaLabelFormatter {
    /// Compact pill-friendly area label:
    /// "Lincoln Park, Chicago, IL" -> "Lincoln Park"
    /// "Chicago, IL, United States" -> "Chicago"
    static func shortDisplayName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Choose Area" }
        let firstSegment = trimmed.split(separator: ",", maxSplits: 1).first
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? trimmed
        return firstSegment.isEmpty ? trimmed : firstSegment
    }
}
