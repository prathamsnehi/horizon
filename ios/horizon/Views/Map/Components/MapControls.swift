import SwiftUI

struct MapControls: View {
    let model: MapScreenModel
    let mapAvailable: Bool
    let openQuest: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        let perspective = model.camera.perspective
        let distant = perspective != .nearby
        HStack(alignment: .top) {
            Button(action: openQuest) {
                Image(systemName: "bookmark.fill")
                    .font(.title3)
                    .frame(width: 46, height: 46)
            }
            .liquidGlass(in: Circle())
            .accessibilityLabel("My quest")

            Spacer(minLength: 4)

            if mapAvailable {
                VStack(spacing: 10) {
                    ForEach(MapPerspective.allCases.filter { $0 != perspective }, id: \.self) { level in
                        Button {
                            model.navigate(level, reducedMotion: reducedMotion)
                        } label: {
                            Image(systemName: level.icon)
                                .font(.title3)
                                .frame(width: 46, height: 46)
                        }
                        .liquidGlass(in: Circle())
                        .accessibilityLabel(level.rawValue)
                    }
                }
            }
        }
        .buttonStyle(PressableButtonStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(distant ? Color.white : Color("AppPrimaryText"))
    }
}
