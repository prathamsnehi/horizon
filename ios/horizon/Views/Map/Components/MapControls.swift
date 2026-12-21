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
                Eyebrow(text: "Horizon · Demo", color: Color("AppPrimary"))
                Text(perspective == .globe ? "Earth" : perspective == .country ? "Overview" : "Chicago")
                    .font(.largeTitle.bold())
                    .contentTransition(.opacity)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            Spacer(minLength: 4)
            Button(action: openQuest) {
                Image(systemName: "bookmark.fill")
                    .font(.title3)
                    .frame(width: 46, height: 46)
            }
            .liquidGlass(in: Circle())
            .accessibilityLabel("My quest")
            if mapAvailable {
                if model.camera.pose.zoom > 12.3 {
                    Button {
                        model.camera.toggle3D(animated: !reducedMotion)
                    } label: {
                        Text(model.camera.is3D ? "2D" : "3D")
                            .font(.headline.bold())
                            .frame(width: 46, height: 46)
                    }
                    .liquidGlass(in: Circle())
                    .accessibilityLabel(model.camera.is3D ? "Switch to 2D" : "Switch to 3D")
                }
                Button {
                    model.expanded = false
                    model.camera.frame(model.explored.boundingBoxOfPath.insetBy(dx: -65, dy: -104),
                                       showingCard: model.selected != nil, animated: !reducedMotion)
                } label: {
                    Image(systemName: "viewfinder")
                        .font(.title2.weight(.medium))
                        .frame(width: 46, height: 46)
                }
                .liquidGlass(in: Circle())
                .accessibilityLabel("Show explored area")
            }
        }
        .buttonStyle(PressableButtonStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(Color("AppPrimaryText"))
        .background {
            LinearGradient(stops: [
                .init(color: Color("AppBackground"), location: 0),
                .init(color: Color("AppBackground").opacity(0.9), location: 0.78),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
                .padding(.horizontal, -20)
                .padding(.bottom, -12)
                .padding(.top, -8)
                .ignoresSafeArea(edges: .top)
                .opacity(mapAvailable ? 0.95 : 0)
                .allowsHitTesting(false)
        }
    }
}
