import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let mapAvailable: Bool
    let openQuest: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        let perspective = model.camera.pose.perspective
        return HStack {
            Text(perspective == .globe ? "Earth" : perspective == .country ? "Overview" : "Chicago")
                .font(.largeTitle.bold())
                .contentTransition(.opacity)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .shadow(color: Color("AppBackground").opacity(0.55), radius: 3)
            Spacer(minLength: 4)
            Button(action: openQuest) {
                Image(systemName: "bookmark.fill")
                    .font(.title3)
                    .frame(width: 46, height: 46)
            }
            .liquidGlass(in: Circle())
            .accessibilityLabel("My quest")
            if mapAvailable && model.camera.pose.zoom > 12.3 {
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
        }
        .buttonStyle(PressableButtonStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(Color("AppPrimaryText"))
    }
}
