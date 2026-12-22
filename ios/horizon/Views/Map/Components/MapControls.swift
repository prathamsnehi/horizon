import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let mapAvailable: Bool
    let openQuest: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        let perspective = model.camera.perspective
        let distant = perspective != .nearby
        return HStack {
            Text(perspective == .globe ? "Earth" : perspective == .country ? model.city.country : model.city.name)
                .font(.largeTitle.bold())
                .contentTransition(.opacity)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .shadow(color: (distant ? Color.black : Color("AppBackground")).opacity(0.75), radius: 3)
            Spacer(minLength: 4)
            Button(action: openQuest) {
                Image(systemName: "bookmark.fill")
                    .font(.title3)
                    .frame(width: 46, height: 46)
            }
            .liquidGlass(in: Circle())
            .accessibilityLabel("My quest")
            if mapAvailable && model.camera.canTilt {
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
        .foregroundStyle(distant ? Color.white : Color("AppPrimaryText"))
    }
}
