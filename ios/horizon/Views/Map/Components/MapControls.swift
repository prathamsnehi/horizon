import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let mapAvailable: Bool
    let openQuest: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        let perspective = model.camera.pose.perspective
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("Horizon · Demo", systemImage: "circle.hexagongrid.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.82))
                Text(perspective == .globe ? "Earth" : perspective == .country ? "Overview" : "Chicago")
                    .font(.title.bold())
                    .tracking(-0.8)
                    .contentTransition(.opacity)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.8), radius: 5)
            Spacer(minLength: 4)
            Button(action: openQuest) {
                Image(systemName: "bookmark.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
            }
            .liquidGlass(in: Circle(), tint: .black.opacity(0.24))
            .accessibilityLabel("My quest")
            if mapAvailable {
                if model.camera.pose.zoom > 12.3 {
                    Button {
                        model.camera.toggle3D(animated: !reducedMotion)
                    } label: {
                        Text(model.camera.is3D ? "2D" : "3D")
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                    }
                    .liquidGlass(in: Circle(), tint: .black.opacity(0.24))
                    .accessibilityLabel(model.camera.is3D ? "Switch to 2D" : "Switch to 3D")
                }
                Button {
                    model.expanded = false
                    model.camera.frame(model.explored.boundingBoxOfPath.insetBy(dx: -65, dy: -104),
                                       showingCard: model.selected != nil, animated: !reducedMotion)
                } label: {
                    Image(systemName: "viewfinder")
                        .font(.title2.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                }
                .liquidGlass(in: Circle(), tint: .black.opacity(0.24))
                .accessibilityLabel("Show explored area")
            }
        }
        .buttonStyle(PressableButtonStyle())
    }
}
