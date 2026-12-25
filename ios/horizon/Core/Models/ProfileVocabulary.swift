//
//  ProfileVocabulary.swift
//  horizon
//
//  The 8 high-signal exploration tastes presented as a fast single-screen
//  2-column grid in onboarding and editable in Settings.
//

import Foundation

struct TasteCard: Identifiable, Hashable, Sendable {
    let label: String
    let icon: String

    var id: String { label }

    static let presets: [TasteCard] = [
        TasteCard(label: "Cafes & local food", icon: "cup.and.saucer.fill"),
        TasteCard(label: "Parks & trails", icon: "leaf.fill"),
        TasteCard(label: "Arts & landmarks", icon: "building.columns.fill"),
        TasteCard(label: "Indie shops & markets", icon: "bag.fill"),
        TasteCard(label: "Live music & energy", icon: "music.mic"),
        TasteCard(label: "Quiet hidden corners", icon: "sparkles"),
        TasteCard(label: "Unfamiliar cuisines", icon: "fork.knife"),
        TasteCard(label: "Spontaneous & offbeat", icon: "safari.fill")
    ]
}

enum ProfileVocabulary {
    static let interests: [String] = TasteCard.presets.map(\.label)

    static func pillOptions(presets: [String], selected: [String]) -> [String] {
        presets + selected.filter { value in
            !presets.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
        }
    }
}
