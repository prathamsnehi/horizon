//
//  DeckActionButtons.swift
//  horizon
//
//  Balanced circular action buttons at the bottom of a Sidequest card —
//  tap equivalents of swiping left/right.
//

import SwiftUI

struct DeckActionButtons: View {
    var passIcon = "xmark"
    var passLabel = "Pass"
    var commitIcon = "mappin.and.ellipse"
    var commitLabel = "Pin"
    var captionColor: Color = Color("AppSecondaryText")
    var passAccessibilityLabel: String? = nil
    var commitAccessibilityLabel: String? = nil
    let onPass: () -> Void
    let onCommit: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 44) {
            VStack(spacing: 6) {
                Button(action: onPass) {
                    Image(systemName: passIcon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(width: 56, height: 56)
                        .background(Color("AppBackground"), in: Circle())
                        .overlay(
                            Circle().strokeBorder(Color("AppSecondaryText").opacity(0.18), lineWidth: 0.75)
                        )
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(passAccessibilityLabel ?? passLabel)

                Text(passLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(captionColor)
            }

            VStack(spacing: 6) {
                Button(action: onCommit) {
                    Image(systemName: commitIcon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color("AppOnPrimary"))
                        .frame(width: 56, height: 56)
                        .background(Color("AppPrimary"), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(commitAccessibilityLabel ?? commitLabel)

                Text(commitLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(captionColor)
            }
        }
    }
}
