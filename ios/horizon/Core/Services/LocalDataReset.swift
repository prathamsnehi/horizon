//
//  LocalDataReset.swift
//  horizon
//
//  "Delete all data" in Settings: wipes profiles, Sidequests, and photos,
//  then returns to onboarding. Preserves the anonymous Firebase Auth session.
//

import Foundation
import SwiftData
import UIKit

@MainActor
enum LocalDataReset {
    static func wipe(context: ModelContext) {
        let quests = (try? context.fetch(FetchDescriptor<Quest>())) ?? []
        for quest in quests {
            context.delete(quest)
        }

        let photos = (try? context.fetch(FetchDescriptor<QuestPhoto>())) ?? []
        for photo in photos {
            context.delete(photo)
        }

        let profiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        for profile in profiles {
            context.delete(profile)
        }

        try? context.save()
        UserDefaults.standard.set(false, forKey: "hasCompletedOnboarding")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
