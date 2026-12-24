//
//  SettingsScreenModel.swift
//  horizon
//
//  Draft behind the Settings editor: loads streamlined UserProfile fields,
//  and writes them back on Save (recording manual boldness override when tuned).
//

import Foundation
import UIKit

@Observable
@MainActor
final class SettingsScreenModel: ProfileDraft {
    var interests: [String]
    var boldnessBaseline: Int
    var budget: [BudgetLevel]
    var transportation: [TransportationMode]
    var selectedArea: SelectedExploreArea?
    var additionalContext: String

    init(profile: UserProfile) {
        interests = profile.interests
        boldnessBaseline = profile.manualBoldnessOverride ?? profile.boldnessBaseline
        budget = profile.budget
        transportation = profile.transportation
        additionalContext = profile.additionalContext ?? ""

        if let lat = profile.exploreLatitude,
           let lon = profile.exploreLongitude,
           !profile.exploreAreaName.isEmpty {
            selectedArea = SelectedExploreArea(name: profile.exploreAreaName, latitude: lat, longitude: lon)
        } else {
            selectedArea = nil
        }
    }

    var canSave: Bool { isComplete }

    func save(to profile: UserProfile) {
        guard canSave else { return }
        apply(to: profile, recordManualBoldnessOverride: true)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
