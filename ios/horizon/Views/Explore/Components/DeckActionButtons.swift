import SwiftUI

struct DeckActionButtons: View {
    let onPass: () -> Void
    let onPin: () -> Void

    var body: some View {
        HStack(spacing: 60) {
            action("Pass", icon: "xmark", color: Color.secondary.opacity(0.14), perform: onPass)
            action("Pin", icon: "mappin.and.ellipse", color: Color("AppPrimary"), ink: Color("AppOnPrimary"), perform: onPin)
                .accessibilityLabel("Pin for Later")
        }
    }

    private func action(_ title: String, icon: String, color: Color,
                        ink: Color = .primary, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(ink)
                    .frame(width: 64, height: 64)
                    .background(color, in: Circle())
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
