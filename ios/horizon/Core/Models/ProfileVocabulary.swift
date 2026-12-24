//
//  ProfileVocabulary.swift
//  horizon
//
//  The 8 high-signal taste cards presented in onboarding (reusing SwipeDeck)
//  and editable in Settings. Maps directly to real-world exploration tastes.
//

import Foundation

struct TasteCard: Identifiable, Hashable, Sendable {
    let label: String
    let subtitle: String
    /// Bundled asset name in Assets.xcassets (taste-cards / edge-cards).
    let photo: String
    let photoCredit: String
    let icon: String

    var id: String { label }

    static let presets: [TasteCard] = [
        TasteCard(
            label: "Cafes & local food",
            subtitle: "Independent coffee roasters, bakeries, and neighborhood eats.",
            photo: "eating-alone",
            photoCredit: "tuan1561",
            icon: "cup.and.saucer.fill"
        ),
        TasteCard(
            label: "Parks & trails",
            subtitle: "Waterfronts, overlooks, botanical gardens, and scenic walks.",
            photo: "physical-discomfort",
            photoCredit: "kev.wolf",
            icon: "leaf.fill"
        ),
        TasteCard(
            label: "Arts & landmarks",
            subtitle: "Museums, galleries, architecture, and defining local icons.",
            photo: "unfamiliar-town",
            photoCredit: "diegosmarines",
            icon: "building.columns.fill"
        ),
        TasteCard(
            label: "Indie shops & markets",
            subtitle: "Bookstores, vinyl records, vintage finds, and street markets.",
            photo: "beginner",
            photoCredit: "adspedia",
            icon: "bag.fill"
        ),
        TasteCard(
            label: "Live music & energy",
            subtitle: "Jazz clubs, live venues, craft breweries, and lively squares.",
            photo: "events-solo",
            photoCredit: "rawminh",
            icon: "music.mic"
        ),
        TasteCard(
            label: "Quiet hidden corners",
            subtitle: "Tucked-away courtyards, libraries, tea houses, and peaceful views.",
            photo: "talk-strangers",
            photoCredit: "harlimarten",
            icon: "sparkles"
        ),
        TasteCard(
            label: "Unfamiliar cuisines",
            subtitle: "Global flavors, family-run kitchens, and dishes you've never tried.",
            photo: "unfamiliar-food",
            photoCredit: "cranky.bear",
            icon: "fork.knife"
        ),
        TasteCard(
            label: "Spontaneous & offbeat",
            subtitle: "Unexpected detours, quirky local spots, and going without a script.",
            photo: "no-plan",
            photoCredit: "miketenfotografia",
            icon: "safari.fill"
        )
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
