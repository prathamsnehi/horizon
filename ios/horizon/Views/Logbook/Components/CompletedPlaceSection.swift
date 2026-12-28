//
//  CompletedPlaceSection.swift
//  horizon
//
//  Where this Sidequest was unlocked: 3D satellite snapshot preview,
//  first-party place label, Show on Map deep-link, and Apple Maps Place Info.
//

import SwiftUI

struct CompletedPlaceSection: View {
    let quest: Quest
    let onShowOnMap: () -> Void
    let onOpenPlaceInfo: () -> Void

    @State private var snapshot: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Place")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("AppSecondaryText"))

            ZStack {
                if let snapshot {
                    Image(uiImage: snapshot)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color("AppSurface")
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 160)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(quest.placeDisplayName)
                    .font(.headline)
                    .foregroundStyle(Color("AppPrimaryText"))
                if let locality = quest.locality, !locality.isEmpty {
                    Text(locality)
                        .font(.subheadline)
                        .foregroundStyle(Color("AppSecondaryText"))
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack { actions }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading) { actions }
            }
            .buttonStyle(.bordered)
            .tint(.primary)
        }
        .task(id: quest.id) {
            snapshot = await PlaceSnapshotService.shared.satelliteHero(
                questID: quest.id,
                coordinate: quest.coordinate,
                unlockRadiusMeters: quest.unlockRadiusMeters
            )
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button("Show on Map", systemImage: "map", action: onShowOnMap)
        Button("Place Info", systemImage: "info.circle", action: onOpenPlaceInfo)
    }
}
