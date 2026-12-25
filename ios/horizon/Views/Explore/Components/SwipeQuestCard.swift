//
//  SwipeQuestCard.swift
//  horizon
//
//  Minimal, editorial Sidequest card for the 6-card Explore deck (and Map
//  "Explore this area" modal sheet). Uses 100% native Apple MapKit visuals:
//  - Width-constrained 3D realistic satellite unlock hero (unobstructed Maps)
//  - Optional Look Around storefront inset bottom-right
//  - Clean, breathable lower half with zero truncation and 1-tap Place Info.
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
                heroSection(width: geo.size.width, height: min(geo.size.height * 0.42, 270))
                detailsSection
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(Color("AppSurface"))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(quest.title), card \(position) of \(total)")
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

    // MARK: Native MapKit 3D Satellite Hero + Optional Look Around Inset

    private func heroSection(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if let snapshot = satelliteSnapshot {
                Image(uiImage: snapshot)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
            } else {
                LinearGradient(
                    colors: [
                        Color("AppMapAccent").opacity(0.24),
                        Color(red: 0.08, green: 0.11, blue: 0.15)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    Image(systemName: "map.fill")
                        .font(.title2)
                        .foregroundStyle(Color("AppMapAccent").opacity(0.6))
                }
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.32)],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .frame(width: width, height: height)
        .clipped()
        .overlay(alignment: .topLeading) {
            if quest.discoveryKind == .iconic {
                HStack(spacing: 5) {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(Color("AppMapAccent"))
                    Text("MUST-SEE")
                        .font(.caption2.weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(Color("AppMapAccent"))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(.black.opacity(0.56), in: Capsule())
                .padding(14)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let lookAroundBadge {
                Button {
                    onOpenLookAround(lookAroundBadge.scene)
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        Image(uiImage: lookAroundBadge.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 62, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(.white.opacity(0.75), lineWidth: 1.25)
                            )

                        Image(systemName: "binoculars.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3.5)
                            .background(.black.opacity(0.65), in: Circle())
                            .padding(3.5)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                }
                .buttonStyle(PressableButtonStyle())
                .padding(12)
                .accessibilityLabel("Preview street view")
            }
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
                .foregroundStyle(Color("AppOnPrimary"))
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

    // MARK: Card Details (Spacious, Zero Truncation)

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .vertical) {
                detailsTextBlock
                ScrollView(showsIndicators: false) {
                    detailsTextBlock
                }
            }

            Spacer(minLength: 6)

            DeckActionButtons(
                passIcon: "xmark",
                passLabel: "Pass",
                commitIcon: "mappin.and.ellipse",
                commitLabel: "Pin",
                onPass: onPass,
                onCommit: onPin
            )
            .frame(maxWidth: .infinity)
            .padding(.bottom, 2)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var detailsTextBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(quest.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onOpenPlaceInfo) {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(Color("AppPrimary"))
                    Text(quest.placeLine)
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color("AppSecondaryText"))
                }
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color("AppBackground"), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Place info for \(quest.placeDisplayName)")

            HStack(spacing: 6) {
                Text(quest.boldnessTier.displayName)
                    .foregroundStyle(quest.boldnessTier.displayColor)
                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))
                Text(quest.formattedActivityTime)
                    .foregroundStyle(Color("AppSecondaryText"))
                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))
                Text(quest.formattedUnlockRadius)
                    .foregroundStyle(Color("AppSecondaryText"))
            }
            .font(.footnote.weight(.medium))

            Text(quest.actionDescription)
                .font(.subheadline)
                .foregroundStyle(Color("AppPrimaryText").opacity(0.9))
                .lineSpacing(2)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
