//
//  BaseCard.swift
//  horizon
//
//  End-of-deck / empty / retry bookend card for an Explore area.
//

import SwiftUI

struct BaseCard: View {
    let areaName: String
    let activePinCount: Int
    let emptyMessage: String?
    let errorMessage: String?
    let onRefresh: () -> Void
    let onViewMap: () -> Void
    let onSwitchArea: (() -> Void)?

    var body: some View {
        ZStack {
            VStack(spacing: 16) {
                Spacer()

                Eyebrow(text: areaName.isEmpty ? "EXPLORE" : areaName, color: Color("AppPrimary"))

                Text(headline)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(Color("AppSecondaryText"))
                    .multilineTextAlignment(.center)

                VStack(spacing: 12) {
                    Button(action: onRefresh) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                            Text(errorMessage != nil ? "Try Again" : "Find Fresh Sidequests")
                        }
                        .primaryCapsule()
                    }
                    .buttonStyle(PressableButtonStyle())

                    if activePinCount > 0 {
                        Button(action: onViewMap) {
                            HStack(spacing: 8) {
                                Image(systemName: "map.fill")
                                Text(activePinCount == 1 ? "View 1 Pinned on Map" : "View \(activePinCount) Pinned on Map")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color("AppPrimaryText"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(
                                Capsule().strokeBorder(Color("AppSecondaryText").opacity(0.32), lineWidth: 1)
                            )
                        }
                        .buttonStyle(PressableButtonStyle())
                    }

                    if let onSwitchArea {
                        Button(action: onSwitchArea) {
                            Text("Switch Explore Area")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color("AppSecondaryText"))
                                .padding(.top, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 14)

                Spacer()
            }
            .padding(.horizontal, 30)
        }
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(Color("AppSurface"))
        )
    }

    private var headline: String {
        if errorMessage != nil { return "Couldn't reach the scout." }
        if emptyMessage != nil { return "Nothing new right here." }
        return activePinCount > 0 ? "You're set to explore." : "You've seen this set."
    }

    private var subtitle: String {
        if let errorMessage { return errorMessage }
        if let emptyMessage { return emptyMessage }
        if activePinCount > 0 {
            return "Head to the Map to unlock your pinned stops, or scout a fresh batch around \(areaName)."
        }
        return "Pull a fresh batch of Sidequests around \(areaName), or switch to a new neighborhood."
    }
}
