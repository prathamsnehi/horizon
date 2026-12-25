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

            HStack(spacing: 10) {
                Button(action: onShowOnMap) {
                    Label("Show on Map", systemImage: "map")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color("AppSecondaryText").opacity(0.18), lineWidth: 0.5)
                        )
                }
                .buttonStyle(PressableButtonStyle())

                Button(action: onOpenPlaceInfo) {
                    Label("Place Info", systemImage: "info.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color("AppSecondaryText").opacity(0.18), lineWidth: 0.5)
                        )
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
        .task(id: quest.id) {
            snapshot = await PlaceSnapshotService.shared.satelliteHero(
                questID: quest.id,
                coordinate: quest.coordinate,
                unlockRadiusMeters: quest.unlockRadiusMeters
            )
        }
    }
}
