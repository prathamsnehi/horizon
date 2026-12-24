//
//  OnboardingFlowScreenModel.swift
//  horizon
//
//  Streamlined 4-screen onboarding draft:
//  1. Interactive Tap-to-Unlock Hero
//  2. 8-Card Taste Swipe Deck
//  3. Boldness + Mobility + Budget Calibration
//  4. Starting Explore Area (Action-Triggered GPS + Debounced Area Search)
//

import Foundation
import SwiftData

@Observable
@MainActor
final class OnboardingFlowScreenModel: ProfileDraft {
    var interests: [String] = []
    var boldnessBaseline: Int = 2
    var budget: [BudgetLevel] = []
    var transportation: [TransportationMode] = []
    var selectedArea: SelectedExploreArea?
    var additionalContext: String = ""

    var canFinishCalibration: Bool {
        !budget.isEmpty && !transportation.isEmpty
    }

    var canStartExploring: Bool {
        selectedArea != nil && canFinishCalibration
    }

    private var savedProfile: UserProfile?

    /// Persists the singleton UserProfile idempotently (updates existing if
    /// onboarding was interrupted before flipping hasCompletedOnboarding).
    @discardableResult
    func saveProfile(in context: ModelContext) -> UserProfile? {
        guard selectedArea != nil else { return nil }
        if let savedProfile {
            apply(to: savedProfile)
            try? context.save()
            return savedProfile
        }

        let existing = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first
        let profile = existing ?? UserProfile()
        apply(to: profile)
        if existing == nil {
            context.insert(profile)
        }
        try? context.save()
        savedProfile = profile
        return profile
    }
}
