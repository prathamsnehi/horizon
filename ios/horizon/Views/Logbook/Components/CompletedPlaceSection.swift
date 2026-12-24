//
//  CompletedPlaceSection.swift
//  horizon
//
//  Where this Sidequest was unlocked: 3D satellite snapshot preview,
//  first-party place label, and 1-tap Apple Maps Place Info.
//

import SwiftUI

struct CompletedPlaceSection: View {
    let quest: Quest
    let onOpenPlaceInfo: () -> Void

    @State private var snapshot: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "The Place", color: Color("AppPrimary"), number: "03")

            ZStack {
                if let snapshot {
                    Image(uiImage: snapshot)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color("AppBackground")
                }
            }
            .frame(height: 168)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(quest.placeDisplayName)
                        .font(.headline)
                        .foregroundStyle(Color("AppPrimaryText"))
                    if let locality = quest.locality, !locality.isEmpty {
                        Text(locality)
                            .font(.subheadline)
                            .foregroundStyle(Color("AppSecondaryText"))
                    }
                }
                Spacer()
                Button(action: onOpenPlaceInfo) {
                    Label("Place Info", systemImage: "info.circle")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color("AppPrimary"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color("AppPrimary").opacity(0.14), in: Capsule())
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
