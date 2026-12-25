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

    private var shortArea: String {
        AreaLabelFormatter.shortDisplayName(areaName)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 14) {
                Spacer()

                HStack(spacing: 5) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.caption2.weight(.semibold))
                    Text(shortArea)
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color("AppPrimary"))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color("AppPrimary").opacity(0.12), in: Capsule())

                Text(headline)
                    .font(.title.weight(.bold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.subheadline)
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
                            .padding(.vertical, 14)
                            .background(
                                Capsule().strokeBorder(Color("AppSecondaryText").opacity(0.30), lineWidth: 1)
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
                .padding(.top, 12)

                Spacer()
            }
            .padding(.horizontal, 28)
        }
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(Color("AppSurface"))
        )
    }

    private var headline: String {
        if errorMessage != nil { return "Couldn't load Sidequests." }
        if emptyMessage != nil { return "Nothing new right here." }
        return activePinCount > 0 ? "You're set to explore." : "You've seen this set."
    }

    private var subtitle: String {
        if let errorMessage { return errorMessage }
        if let emptyMessage { return emptyMessage }
        if activePinCount > 0 {
            return "Head to the Map to unlock your pinned stops, or find a fresh batch around \(shortArea)."
        }
        return "Find a fresh batch of Sidequests around \(shortArea), or switch to a new neighborhood."
    }
}
