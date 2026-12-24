//
//  MapControls.swift
//  horizon
//
//  Top floating Map HUD: always-visible Area Selector pill + live pinned
//  Sidequests pill + Nearby/Country/Globe perspective stack.
//

import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let worldStore: WorldStore
    let mapAvailable: Bool
    let onOpenAreaPicker: () -> Void
    let onOpenExplore: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Always-visible Area Selector pill (explore anywhere on Earth!)
            Button(action: onOpenAreaPicker) {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimary"))
                    Text(model.activeAreaName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color("AppSecondaryText"))
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .contentShape(Capsule())
            }
            .liquidGlass(in: Capsule())
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Explore area: \(model.activeAreaName)")
            .accessibilityHint("Switch city, neighborhood, or campus")

            Spacer(minLength: 4)

            if mapAvailable {
                VStack(alignment: .trailing, spacing: 10) {
                    ForEach(MapPerspective.allCases, id: \.self) { level in
                        let isCurrent = model.camera.perspective == level
                        Button {
                            model.navigate(
                                level,
                                pockets: worldStore.fogPockets,
                                activePins: worldStore.activePins,
                                reducedMotion: reducedMotion
                            )
                        } label: {
                            Image(systemName: level.icon)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(
                                    isCurrent
                                        ? Color("AppPrimary")
                                        : (model.camera.perspective == .nearby ? Color("AppPrimaryText") : .white)
                                )
                                .frame(width: 44, height: 44)
                        }
                        .liquidGlass(in: Circle())
                        .accessibilityLabel(level.rawValue)
                    }
                }
            }
        }
        .buttonStyle(PressableButtonStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
