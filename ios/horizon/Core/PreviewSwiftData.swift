//
//  PreviewSwiftData.swift
//  horizon
//
//  In-memory SwiftData container seeded with representative Sidequests
//  (completed, multi-active, Live Drop, and available deck cards).
//

import Foundation
import SwiftData
import UIKit

@MainActor
enum PreviewSwiftData {
    static let container: ModelContainer = {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container: ModelContainer
        do {
            container = try ModelContainer(
                for: Quest.self, QuestPhoto.self, UserProfile.self,
                configurations: config
            )
        } catch {
            fatalError("Could not create preview ModelContainer: \(error)")
        }
        seed(into: container.mainContext)
        return container
    }()

    static let worldStore = WorldStore(container: container)

    private static func seed(into context: ModelContext) {
        let profile = UserProfile()
        profile.interests = ["Cafes & local food", "Parks & trails", "Arts & landmarks", "Indie shops & markets"]
        profile.boldnessBaseline = 2
        profile.budget = [.free, .cheap, .moderate]
        profile.transportation = [.walking, .publicTransport]
        profile.exploreAreaName = "Downtown Chicago"
        profile.exploreLatitude = 41.88322
        profile.exploreLongitude = -87.62785
        context.insert(profile)

        let activeIconic = Quest(
            title: "Under the Tiffany Dome",
            actionDescription: "Step inside the Chicago Cultural Center, head up to Preston Bradley Hall, and find the largest Tiffany stained-glass dome in the world.",
            whyHere: "A free architectural marvel hiding in plain sight on Michigan Ave.",
            estimatedActivityMinutes: 35,
            categories: ["Arts & landmarks", "Architecture"],
            status: .active,
            boldnessTier: .chill,
            boldnessScore: 1.5,
            discoveryKind: .iconic,
            origin: .area,
            areaKey: "41.88,-87.63",
            placeDisplayName: "Chicago Cultural Center",
            locality: "Chicago",
            latitude: 41.88335,
            longitude: -87.62515,
            distanceMiles: 0.3,
            admin1Code: "US-IL",
            macroRegionCode: USRegions.midwest,
            countryCode: "US",
            unlockScale: .landmark,
            unlockRadiusMeters: 340
        )
        activeIconic.acceptedAt = .now

        let liveDrop = Quest(
            title: "Golden Hour on the Riverwalk",
            actionDescription: "Walk the lower path past Wabash Bridge before sunset and pick a spot by the water to watch the skyline lights switch on.",
            whyHere: "Clear skies and crisp evening light along the river.",
            estimatedActivityMinutes: 30,
            categories: ["Parks & trails", "Waterfront"],
            status: .active,
            boldnessTier: .spontaneous,
            boldnessScore: 2.6,
            discoveryKind: .liveDrop,
            origin: .liveDrop,
            areaKey: "41.88,-87.63",
            expiresAt: Date.now.addingTimeInterval(4 * 3600),
            liveReason: "Clear golden hour",
            placeDisplayName: "Chicago Riverwalk",
            locality: "Chicago",
            latitude: 41.88750,
            longitude: -87.62799,
            distanceMiles: 0.4,
            admin1Code: "US-IL",
            macroRegionCode: USRegions.midwest,
            countryCode: "US",
            unlockScale: .neighborhood,
            unlockRadiusMeters: 280
        )

        let deckCard = Quest(
            title: "Counter Pour & Local Roast",
            actionDescription: "Ask the barista for whatever single-origin pour-over they are excited about today and enjoy it away from your phone.",
            whyHere: "Independent neighborhood roaster tucked off State Street.",
            estimatedActivityMinutes: 25,
            categories: ["Cafes & local food"],
            status: .available,
            boldnessTier: .spontaneous,
            boldnessScore: 2.5,
            discoveryKind: .personal,
            origin: .area,
            areaKey: "41.88,-87.63",
            placeDisplayName: "Dollop Coffee Co.",
            locality: "Chicago",
            latitude: 41.8805,
            longitude: -87.6312,
            distanceMiles: 0.5,
            admin1Code: "US-IL",
            macroRegionCode: USRegions.midwest,
            countryCode: "US",
            unlockScale: .micro,
            unlockRadiusMeters: 180
        )

        let completedQuest = Quest(
            title: "Silver Skyline Reflection",
            actionDescription: "Walk beneath the arch of Cloud Gate and find the sharpest distorted angle of the Loop towers.",
            whyHere: "Chicago's signature plaza sculpture.",
            estimatedActivityMinutes: 20,
            categories: ["Arts & landmarks"],
            status: .available,
            boldnessTier: .chill,
            boldnessScore: 1.4,
            discoveryKind: .iconic,
            origin: .area,
            areaKey: "41.88,-87.63",
            placeDisplayName: "Cloud Gate",
            locality: "Chicago",
            latitude: 41.88266,
            longitude: -87.62331,
            distanceMiles: 0.3,
            admin1Code: "US-IL",
            macroRegionCode: USRegions.midwest,
            countryCode: "US",
            unlockScale: .landmark,
            unlockRadiusMeters: 310
        )

        context.insert(activeIconic)
        context.insert(liveDrop)
        context.insert(deckCard)
        context.insert(completedQuest)

        if let sample = UIImage(named: "sunset-sample") {
            let prepared = PhotoCache.prepareForStorage(sample)
            if let full = prepared.full {
                completedQuest.markCompleted(
                    journal: "Caught the afternoon sun hitting the lakefront towers.",
                    perceived: .easygoing,
                    fullResolutionPhotos: [full],
                    coverThumbnail: prepared.coverThumbnail,
                    in: context
                )
            }
        }
        try? context.save()
    }
}
