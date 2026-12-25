//
//  CompletedQuestDetailScreen.swift
//  horizon
//
//  Editorial memory detail for an unlocked Sidequest: full-bleed photo hero,
//  borderless journal/place/prompt flow, inline editing, Show on Map, and
//  1-tap Apple Maps Place Info.
//

import MapKit
import SwiftData
import SwiftUI

struct CompletedQuestDetailScreen: View {
    let quest: Quest
    var onShowOnMap: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var showPlaceInfo = false
    @State private var placeInfoItem: MKMapItem?

    private var hasPhotos: Bool { !quest.orderedPhotos.isEmpty }

    var body: some View {
        ZStack {
            Color("AppBackground").ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    if hasPhotos || isEditing {
                        CompletedGallerySection(quest: quest, isEditing: isEditing)
                    }

                    VStack(alignment: .leading, spacing: 20) {
                        headerBlock

                        if isEditing || (quest.journalEntry?.isEmpty == false) {
                            CompletedStorySection(quest: quest, isEditing: isEditing)
                        }

                        Divider().opacity(0.5)

                        CompletedPlaceSection(
                            quest: quest,
                            onShowOnMap: {
                                if let onShowOnMap {
                                    onShowOnMap()
                                } else {
                                    dismiss()
                                }
                            },
                            onOpenPlaceInfo: openPlaceInfo
                        )

                        Divider().opacity(0.5)

                        CompletedBriefingSection(quest: quest)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, (!hasPhotos && !isEditing) ? 12 : 0)
                    .padding(.bottom, 32)
                }
            }
            .ignoresSafeArea(edges: (!isEditing && hasPhotos) ? .top : [])
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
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

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let date = quest.completedAt {
                Text(date.formatted(date: .long, time: .omitted))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color("AppSecondaryText"))
            }

            Text(quest.title)
                .font(.title.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))

            HStack(spacing: 8) {
                BoldnessPips(tier: quest.boldnessTier)
                Text(quest.boldnessTier.displayName)
                    .foregroundStyle(quest.boldnessTier.displayColor)
                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))
                Label(quest.formattedUnlockRadius, systemImage: "rays")
                    .foregroundStyle(Color("AppSecondaryText"))
            }
            .font(.footnote.weight(.medium))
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
