//
//  ProfileDraft.swift
//  horizon
//
//  Editable preference draft shared between Onboarding and Settings.
//

import Foundation

struct SelectedExploreArea: Equatable, Hashable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double
    let isNeighborhoodOrCampus: Bool

    init(name: String, latitude: Double, longitude: Double, isNeighborhoodOrCampus: Bool = false) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.isNeighborhoodOrCampus = isNeighborhoodOrCampus
    }
}

@MainActor
protocol ProfileDraft: AnyObject {
    var interests: [String] { get set }
    var boldnessBaseline: Int { get set }
    var budget: [BudgetLevel] { get set }
    var transportation: [TransportationMode] { get set }
    var selectedArea: SelectedExploreArea? { get set }
    var additionalContext: String { get set }
}

extension ProfileDraft {
    func toggleInterest(_ value: String) { toggle(value, in: &interests) }
    func toggleBudget(_ value: BudgetLevel) { toggle(value, in: &budget) }
    func toggleTransportation(_ value: TransportationMode) { toggle(value, in: &transportation) }

    func addCustomInterest(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= ValidationLimits.profileStringChars else { return }
        guard interests.count < ValidationLimits.profileArrayItems else { return }
        guard !interests.contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) else { return }
        interests.append(value)
    }

    private func toggle<T: Equatable>(_ value: T, in list: inout [T]) {
        if let index = list.firstIndex(of: value) {
            list.remove(at: index)
        } else {
            list.append(value)
        }
    }

    var isComplete: Bool {
        !budget.isEmpty && !transportation.isEmpty && selectedArea != nil
    }

    func apply(to profile: UserProfile, recordManualBoldnessOverride: Bool = false) {
        guard let selectedArea else { return }

        // If the user skipped all 8 taste cards, fall back gracefully to a balanced starter mix.
        profile.interests = interests.isEmpty
            ? Array(ProfileVocabulary.interests.prefix(4))
            : interests

        let effectiveBaseline = profile.manualBoldnessOverride ?? profile.boldnessBaseline
        if recordManualBoldnessOverride && effectiveBaseline != boldnessBaseline {
            profile.manualBoldnessOverride = boldnessBaseline
            profile.manualBoldnessOverrideAt = .now
        }
        profile.boldnessBaseline = boldnessBaseline
        profile.budget = budget
        profile.transportation = transportation
        profile.exploreAreaName = selectedArea.name
        profile.exploreLatitude = selectedArea.latitude
        profile.exploreLongitude = selectedArea.longitude
        let trimmed = additionalContext.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.additionalContext = trimmed.isEmpty ? nil : trimmed
        profile.updatedAt = .now
    }
}
