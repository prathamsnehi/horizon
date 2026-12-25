//
//  MapControls.swift
//  horizon
//
//  Top floating Map HUD: always-visible Area Selector pill + unified Apple Maps–
//  style vertical Liquid Glass altitude switcher (City · Region · Globe).
//

import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let worldStore: WorldStore
    let mapAvailable: Bool
    let onOpenAreaPicker: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Namespace private var perspectiveNS

    private var shortAreaName: String {
        AreaLabelFormatter.shortDisplayName(model.activeAreaName)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Always-visible Area Selector pill (explore anywhere on Earth)
            Button(action: onOpenAreaPicker) {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppMapAccent"))
                    Text(shortAreaName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .contentShape(Capsule())
            }
            .liquidGlass(in: Capsule())
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Explore area: \(shortAreaName)")
            .accessibilityHint("Switch city, neighborhood, or campus")

            Spacer(minLength: 4)

            if mapAvailable {
                VStack(spacing: 0) {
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
                            ZStack {
                                if isCurrent {
                                    Circle()
                                        .fill(Color("AppMapAccent").opacity(0.20))
                                        .frame(width: 34, height: 34)
                                        .matchedGeometryEffect(id: "activePerspective", in: perspectiveNS)
                                }
                                Image(systemName: level.icon)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(isCurrent ? Color("AppMapAccent") : .white.opacity(0.84))
                            }
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(level.accessibilityTitle)
                        .accessibilityAddTraits(isCurrent ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
                .liquidGlass(in: Capsule())
                .animation(reducedMotion ? nil : .snappy(duration: 0.24), value: model.camera.perspective)
            }
        }
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
