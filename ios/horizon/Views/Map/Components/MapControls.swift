import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let worldStore: WorldStore

    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        HStack {
            Spacer()
            Menu {
                ForEach(MapPerspective.allCases.filter { $0 != .metro }, id: \.self) { level in
                    Button(level.accessibilityTitle, systemImage: level.icon) {
                        model.navigate(level, pockets: worldStore.fogPockets,
                                       activePins: worldStore.activePins, reducedMotion: reducedMotion)
                    }
                }
            } label: {
                Image(systemName: model.camera.perspective.icon)
                    .frame(minWidth: 28, minHeight: 28)
            }
            .accessibilityLabel("Map view")
            .accessibilityValue(model.camera.perspective.accessibilityTitle)
            .buttonBorderShape(.circle)
            .mapButton()
        }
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
