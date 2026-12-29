//
//  SettingsScreenModel.swift
//  horizon
//
//  Draft behind the Settings sheet: tracks real edits via a snapshot,
//  prevents invalid empty selections, and commits silently on Done/dismiss
//  only when something actually changed.
//

import Foundation
import UIKit

@Observable
@MainActor
final class SettingsScreenModel: ProfileDraft {
    private struct Snapshot: Equatable {
        let interests: [String]
        let boldnessBaseline: Int
        let budget: [BudgetLevel]
        let transportation: [TransportationMode]
        let selectedArea: SelectedExploreArea?
        let additionalContext: String
    }

    var interests: [String]
    var boldnessBaseline: Int
    var budget: [BudgetLevel]
    var transportation: [TransportationMode]
    var selectedArea: SelectedExploreArea?
    var additionalContext: String

    private let initial: Snapshot

    init(profile: UserProfile) {
        let initialInterests = profile.interests
        let initialBoldness = profile.manualBoldnessOverride ?? profile.boldnessBaseline
        let initialBudget = profile.budget
        let initialTransportation = profile.transportation
        let initialContext = profile.additionalContext ?? ""
        let initialArea: SelectedExploreArea? = {
            guard let lat = profile.exploreLatitude,
                  let lon = profile.exploreLongitude,
                  !profile.exploreAreaName.isEmpty else {
                return nil
            }
            return SelectedExploreArea(name: profile.exploreAreaName, latitude: lat, longitude: lon, includesMetro: profile.exploreIncludesMetro)
        }()

        interests = initialInterests
        boldnessBaseline = initialBoldness
        budget = initialBudget
        transportation = initialTransportation
        selectedArea = initialArea
        additionalContext = initialContext

        initial = Snapshot(
            interests: initialInterests,
            boldnessBaseline: initialBoldness,
            budget: initialBudget,
            transportation: initialTransportation,
            selectedArea: initialArea,
            additionalContext: initialContext
        )
    }

    var hasChanges: Bool {
        Snapshot(
            interests: interests,
            boldnessBaseline: boldnessBaseline,
            budget: budget,
            transportation: transportation,
            selectedArea: selectedArea,
            additionalContext: additionalContext.trimmingCharacters(in: .whitespacesAndNewlines)
        ) != Snapshot(
            interests: initial.interests,
            boldnessBaseline: initial.boldnessBaseline,
            budget: initial.budget,
            transportation: initial.transportation,
            selectedArea: initial.selectedArea,
            additionalContext: initial.additionalContext.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Prevent deselecting the last remaining budget tier so the profile stays valid.
    func toggleBudgetGuarded(_ value: BudgetLevel) {
        if budget.count == 1 && budget.contains(value) {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            return
        }
        toggleBudget(value)
    }

    /// Prevent deselecting the last remaining transportation mode so the profile stays valid.
    func toggleTransportationGuarded(_ value: TransportationMode) {
        if transportation.count == 1 && transportation.contains(value) {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            return
        }
        toggleTransportation(value)
    }

    @discardableResult
    func commitIfChanged(to profile: UserProfile) -> Bool {
        guard hasChanges, isComplete else { return false }
        apply(to: profile, recordManualBoldnessOverride: true)
        return true
    }
}
