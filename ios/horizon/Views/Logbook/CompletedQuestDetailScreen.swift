//
//  CompletedQuestDetailScreen.swift
//  horizon
//
//  Memory detail for an unlocked Sidequest. Uses QuestPhoto child records,
//  inline editing for story & gallery, and 1-tap Apple Maps Place Info.
//

import MapKit
import SwiftData
import SwiftUI

struct CompletedQuestDetailScreen: View {
    let quest: Quest

    @Environment(\.modelContext) private var modelContext
    @State private var isEditing = false
    @State private var showPlaceInfo = false
    @State private var placeInfoItem: MKMapItem?

    var body: some View {
        ZStack {
            AmbientBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    CompletedLogHeader(quest: quest)

                    CompletedGallerySection(quest: quest, isEditing: isEditing)
                        .elevatedCard()

                    CompletedStorySection(quest: quest, isEditing: isEditing)
                        .elevatedCard()

                    CompletedPlaceSection(quest: quest, onOpenPlaceInfo: openPlaceInfo)
                        .elevatedCard()

                    CompletedBriefingSection(quest: quest, number: "04")
                        .elevatedCard()

                    if let label = quest.completedDateLabel {
                        Text("Unlocked \(label)")
                            .font(.caption)
                            .foregroundStyle(Color("AppSecondaryText"))
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 4)
                    }
                }
                .padding(24)
                .padding(.bottom, 24)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isEditing ? "Done" : "Edit") {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isEditing.toggle()
                    }
                    if !isEditing {
                        try? modelContext.save()
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("AppPrimary"))
            }
        }
        .mapItemDetailSheet(isPresented: $showPlaceInfo, item: placeInfoItem, displaysMap: true)
        .task(id: quest.id) {
            MKMapItemHydrator.shared.prewarm(identifierRaw: quest.mkMapItemIdentifier)
        }
    }

    private func openPlaceInfo() {
        Task {
            placeInfoItem = await MKMapItemHydrator.shared.resolve(
                identifierRaw: quest.mkMapItemIdentifier,
                fallbackCoordinate: quest.coordinate,
                fallbackName: quest.placeDisplayName,
                onIdentifierRotated: { latest in
                    quest.mkMapItemIdentifier = latest
                    quest.updatedAt = .now
                    try? modelContext.save()
                }
            )
            showPlaceInfo = true
        }
    }
}

private struct CompletedLogHeader: View {
    let quest: Quest

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: eyebrowText, color: Color("AppPrimary"))

            Text(quest.title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))

            HStack(spacing: 8) {
                BoldnessPips(tier: quest.boldnessTier)
                Text(quest.boldnessTier.displayName)
                    .foregroundStyle(quest.boldnessTier.displayColor)
                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))
                Label(quest.formattedUnlockRadius, systemImage: "rays")
                    .foregroundStyle(Color("AppPrimary"))
            }
            .font(.footnote.weight(.medium))
        }
        .padding(.top, 8)
    }

    private var eyebrowText: String {
        if let label = quest.completedDateLabel {
            "Unlocked · \(label)"
        } else {
            "Unlocked"
        }
    }
}
