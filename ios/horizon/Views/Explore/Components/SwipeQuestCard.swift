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
    let nearbyOrigin: CLLocationCoordinate2D?
    let position: Int
    let total: Int
    let onPass: () -> Void
    let onPin: () -> Void
    let onGo: () -> Void
    let onOpenPlaceInfo: () -> Void
    let onOpenLookAround: (MKLookAroundScene) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                        Color("AppPrimary").opacity(0.24),
                        Color(red: 0.08, green: 0.11, blue: 0.15)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    Image(systemName: "map.fill")
                        .font(.title2)
                        .foregroundStyle(Color("AppPrimary").opacity(0.6))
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
                        .foregroundStyle(Color("AppPrimary"))
                    Text("MUST-SEE")
                        .font(.caption2.weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(Color("AppPrimary"))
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
                .buttonStyle(.plain)
                .padding(12)
                .accessibilityLabel("Preview street view")
            }
        }
    }

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .vertical) {
                detailsTextBlock.fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    detailsTextBlock.padding(.trailing, 6)
                }
                .scrollIndicators(.visible, axes: .vertical)
            }

            Spacer(minLength: 6)

            DeckActionButtons(onPass: onPass, onPin: onPin)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 2)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var activitySummary: String {
        let summary = "\(quest.formattedActivityTime) · \(quest.boldnessTier.displayName)"
        guard let nearbyOrigin else { return summary }
        let distance = MKMapPoint(nearbyOrigin).distance(to: MKMapPoint(quest.coordinate))
        let value = Measurement(value: distance, unit: UnitLength.meters)
        return summary + " · " + value.formatted(.measurement(width: .abbreviated, usage: .road))
    }

    private var detailsTextBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(quest.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Button(action: onOpenPlaceInfo) {
                    Label(quest.placeDisplayName, systemImage: "mappin.and.ellipse")
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows place information")
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Button("Let’s Go", systemImage: "arrow.right.circle", action: onGo)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(.primary)
                    .layoutPriority(1)
                    .accessibilityHint("Pins this Sidequest and opens it on your map")
            }

            Text(activitySummary)
                .font(.footnote)
                .foregroundStyle(.secondary)

            Text(quest.actionDescription)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)

            if !quest.whyHere.isEmpty {
                Text(quest.whyHere)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
