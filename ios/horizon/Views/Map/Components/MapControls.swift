import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let worldStore: WorldStore
    let canOpenActiveQuests: Bool
    let openActiveQuests: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        HStack(alignment: .top) {
            Button(action: openActiveQuests) {
                Image(systemName: "bookmark.fill")
                    .frame(minWidth: 28, minHeight: 28)
            }
            .accessibilityLabel("Active Quests")
            .buttonBorderShape(.circle)
            .mapButton()
            .disabled(!canOpenActiveQuests || model.revealingPocket != nil)

            Spacer()
            VStack(spacing: 10) {
                Button {
                    model.camera.failure = nil
                    navigate(.local)
                } label: {
                    Image(systemName: MapPerspective.local.icon)
                        .frame(minWidth: 28, minHeight: 28)
                }
                .accessibilityLabel("Local view")
                .accessibilityHint("Centers on your current location or saved area")
                .buttonBorderShape(.circle)
                .mapButton()

                Menu {
                    ForEach([MapPerspective.city, .region, .globe], id: \.self) { level in
                        Button(level.accessibilityTitle, systemImage: level.icon) {
                            navigate(level)
                        }
                    }
                } label: {
                    let level = model.camera.perspective
                    Image(systemName: level == .local ? "square.3.layers.3d" : level.icon)
                        .frame(minWidth: 28, minHeight: 28)
                }
                .accessibilityLabel("Map view")
                .accessibilityValue(model.camera.perspective.accessibilityTitle)
                .buttonBorderShape(.circle)
                .mapButton()
                .disabled(model.camera.failure != nil)
            }
        }
        .onChange(of: model.userLocation != nil) { _, available in
            if available && model.awaitingLocalFix { navigate(.local) }
        }
        .onDisappear { model.awaitingLocalFix = false }
    }

    private func navigate(_ level: MapPerspective) {
        model.navigate(level, pockets: worldStore.fogPockets,
                       activePins: worldStore.activePins, reducedMotion: reducedMotion)
    }
}

extension View {
    @ViewBuilder
    func mapButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass).controlSize(.large).tint(.primary)
        } else {
            self.buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 12)
                .background(.regularMaterial, in: Capsule())
        }
    }
}
