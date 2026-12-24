//
//  SwipeQuestCard.swift
//  horizon
//
//  A Sidequest card for the 6-card Explore deck (and Map "Explore this area"
//  modal deck). Uses 100% native Apple MapKit visuals:
//  - 3D realistic satellite MKMapSnapshotter unlock-pocket hero
//  - Optional MKLookAroundSnapshotter corner storefront badge (when covered)
//  - 1-tap Apple Maps Place Info (.mapItemDetailSheet)
//  Static scrims only on the moving card so glass never refracts mid-drag.
//

import MapKit
import SwiftUI

struct SwipeQuestCard: View {
    let quest: Quest
    let position: Int
    let total: Int
    /// -1...1 drag progress for smooth PIN TO MAP / PASS stamps.
    let dragProgress: CGFloat
    let onPass: () -> Void
    let onPin: () -> Void
    let onOpenPlaceInfo: () -> Void
    let onOpenLookAround: (MKLookAroundScene) -> Void

    @State private var satelliteSnapshot: UIImage?
    @State private var lookAroundBadge: (image: UIImage, scene: MKLookAroundScene)?

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                heroSection(height: geo.size.height * 0.48)
                detailsSection
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(Color("AppSurface"))
        )
        .task(id: quest.id) {
            if let cached = PlaceSnapshotService.shared.cachedSatelliteHero(questID: quest.id) {
                satelliteSnapshot = cached
            } else {
                satelliteSnapshot = await PlaceSnapshotService.shared.satelliteHero(
                    questID: quest.id,
                    coordinate: quest.coordinate,
                    unlockRadiusMeters: quest.unlockRadiusMeters
                )
            }
            if let cachedLook = PlaceSnapshotService.shared.cachedLookAround(key: quest.id.uuidString) {
                lookAroundBadge = cachedLook
            } else {
                lookAroundBadge = await PlaceSnapshotService.shared.lookAroundBadge(
                    key: quest.id.uuidString,
                    mapItemIdentifier: quest.mkMapItemIdentifier,
                    coordinate: quest.coordinate,
                    placeName: quest.placeDisplayName
                )
            }
        }
    }

    // MARK: Native MapKit 3D Satellite Hero + Look Around Badge

    private func heroSection(height: CGFloat) -> some View {
        ZStack {
            if let snapshot = satelliteSnapshot {
                Image(uiImage: snapshot)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [
                        Color("AppPrimary").opacity(0.28),
                        Color(red: 0.08, green: 0.11, blue: 0.15)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    VStack(spacing: 8) {
                        Image(systemName: "map.fill")
                            .font(.title2)
                            .foregroundStyle(Color("AppPrimary").opacity(0.65))
                        Text(quest.placeDisplayName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 24)
                }
            }

            // Subtle bottom vignette for crisp badge legibility
            LinearGradient(
                colors: [.clear, .black.opacity(0.55)],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .frame(height: height)
        .clipped()
        .overlay(alignment: .topLeading) {
            HStack(spacing: 6) {
                if quest.discoveryKind == .iconic {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(Color("AppPrimary"))
                }
                Text(quest.discoveryKind.badgeText)
                    .font(.caption2.weight(.bold))
                    .tracking(1.2)
                    .foregroundStyle(quest.discoveryKind == .iconic ? Color("AppPrimary") : .white)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(.black.opacity(0.56), in: Capsule())
            .padding(14)
        }
        .overlay(alignment: .topTrailing) {
            VStack(alignment: .trailing, spacing: 8) {
                Text("\(position) of \(total)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.52), in: Capsule())

                if let lookAroundBadge {
                    Button {
                        onOpenLookAround(lookAroundBadge.scene)
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            Image(uiImage: lookAroundBadge.image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 66, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(.white.opacity(0.75), lineWidth: 1.5)
                                )

                            Image(systemName: "binoculars.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(4)
                                .background(.black.opacity(0.65), in: Circle())
                                .padding(4)
                        }
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Preview street view")
                }
            }
            .padding(14)
        }
        .overlay(alignment: .bottomLeading) {
            HStack(spacing: 8) {
                Button(action: onOpenPlaceInfo) {
                    HStack(spacing: 5) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(Color("AppPrimary"))
                        Text(quest.placeLine)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Image(systemName: "info.circle")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.58), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Place info for \(quest.placeDisplayName)")

                Spacer(minLength: 4)

                Label(quest.formattedUnlockRadius, systemImage: "rays")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("AppPrimary"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.58), in: Capsule())
            }
            .padding(14)
        }
        .overlay {
            swipeStampOverlay
        }
    }

    @ViewBuilder
    private var swipeStampOverlay: some View {
        if dragProgress > 0.14 {
            let alpha = min(1, Double((dragProgress - 0.14) / 0.5))
            Text("PIN TO MAP")
                .font(.headline.weight(.black))
                .tracking(1.6)
                .foregroundStyle(.black)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(Color("AppPrimary"), in: Capsule())
                .rotationEffect(.degrees(-10))
                .opacity(alpha)
                .allowsHitTesting(false)
        } else if dragProgress < -0.14 {
            let alpha = min(1, Double((-dragProgress - 0.14) / 0.5))
            Text("PASS")
                .font(.headline.weight(.black))
                .tracking(1.6)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.black.opacity(0.72), in: Capsule())
                .rotationEffect(.degrees(10))
                .opacity(alpha)
                .allowsHitTesting(false)
        }
    }

    // MARK: Card Details

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(quest.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))
                .lineLimit(2)

            HStack(spacing: 8) {
                BoldnessPips(tier: quest.boldnessTier)

                Text(quest.boldnessTier.displayName)
                    .foregroundStyle(quest.boldnessTier.displayColor)

                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))

                Image(systemName: "clock")
                    .foregroundStyle(Color("AppSecondaryText"))
                Text(quest.formattedActivityTime)
                    .foregroundStyle(Color("AppPrimaryText"))
            }
            .font(.footnote.weight(.medium))

            Text(quest.actionDescription)
                .font(.subheadline)
                .foregroundStyle(Color("AppPrimaryText").opacity(0.9))
                .lineLimit(3)

            if !quest.whyHere.isEmpty {
                Text(quest.whyHere)
                    .font(.caption)
                    .foregroundStyle(Color("AppSecondaryText"))
                    .lineLimit(2)
            }

            CategoryChips(categories: quest.categories, limit: 4)

            Spacer(minLength: 4)

            DeckActionButtons(
                passIcon: "xmark",
                passLabel: "Not now",
                commitIcon: "mappin.and.ellipse",
                commitLabel: "Pin to map",
                onPass: onPass,
                onCommit: onPin
            )
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
