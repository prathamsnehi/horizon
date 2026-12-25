//
//  SubtleErrorPill.swift
//  horizon
//
//  Calm, non-intrusive error feedback shared across Map, Explore, Logbook,
//  Settings, and Onboarding so failures never happen silently.
//

import SwiftUI

/// Floating Liquid Glass error pill (used over Map and Explore deck).
struct SubtleErrorPill: View {
    let message: String
    var retryTitle: String = "Retry"
    var onRetry: (() -> Void)? = nil
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(Color("AppPrimary"))

            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color("AppPrimaryText"))
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 4)

            if let onRetry {
                Button(retryTitle, action: onRetry)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color("AppOnPrimary"))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color("AppPrimary"), in: Capsule())
                    .buttonStyle(PressableButtonStyle())
            }

            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppSecondaryText"))
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss error")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
    }
}

/// Subtle inline error callout for forms, sheets, and sections (Settings,
/// Area Picker, Onboarding, Completion card, Logbook gallery).
struct SubtleInlineError: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color("AppPrimary"))
                .padding(.top, 1)

            Text(message)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color("AppPrimaryText").opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("AppPrimary").opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
