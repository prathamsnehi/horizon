//
//  BaseCard.swift
//  horizon
//
//  Bookends the feed: the first page (city intro / actions) and the page
//  after the last quest (end-of-feed form, since the feed loops).
//

import SwiftUI

struct BaseCard: View {
    enum Form {
        case start, end
    }

    let form: Form
    let city: MapCity
    let hasQuests: Bool
    let activeQuest: MapQuest?
    let hasCompletedAny: Bool
    let onBrowse: () -> Void
    let onViewActive: () -> Void
    let onResetCity: () -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 14) {
                Spacer()

                Eyebrow(text: eyebrow, color: Color("AppPrimary"))

                Text(headline)
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(Color("AppPrimaryText"))
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(Color("AppSecondaryText"))
                    .multilineTextAlignment(.center)

                actionSection
                    .padding(.top, 18)

                Spacer()

                if hasQuests {
                    SwipeCue(text: form == .start ? "swipe to view quests" : "keep swiping to browse again")
                        .padding(.bottom, 20)
                }
            }
            .padding(.horizontal, 32)
        }
        .background(
            RoundedRectangle(cornerRadius: 32)
                .fill(Color("AppSurface"))
        )
    }

    // MARK: Copy

    private var eyebrow: String {
        if hasQuests && form == .end {
            return "End of the Line"
        }
        return city.name
    }

    private var headline: String {
        if hasQuests {
            return switch form {
            case .start: "Where will \(city.name) take you?"
            case .end: "You've seen these."
            }
        }
        if activeQuest != nil {
            return "Final quest in progress"
        }
        return "All explored."
    }

    private var subtitle: String {
        if hasQuests {
            switch form {
            case .start:
                if activeQuest != nil {
                    return "Curated stops are ready around \(city.name), and you have an active quest in progress."
                }
                return "Curated stops are ready around \(city.name). Swipe through to pick your next adventure."
            case .end:
                if activeQuest != nil {
                    return "Keep swiping to browse them again, or jump back to your active quest."
                }
                return "Keep swiping to browse them again, or switch cities above."
            }
        }
        if let activeQuest {
            return "Complete \"\(activeQuest.title)\" to finish unlocking \(city.name)."
        }
        return "You've uncovered every stop in \(city.name). Switch cities above or reset to explore again."
    }

    // MARK: Actions

    @ViewBuilder
    private var actionSection: some View {
        if hasQuests {
            VStack(spacing: 12) {
                if form == .start {
                    Button(action: onBrowse) {
                        HStack(spacing: 8) {
                            Image(systemName: "safari")
                            Text("Browse Quests")
                        }
                        .primaryCapsule()
                    }
                    .buttonStyle(PressableButtonStyle())
                }

                if activeQuest != nil {
                    SecondaryPillButton(
                        title: "View Active Quest",
                        systemImage: "bookmark.fill",
                        action: onViewActive
                    )
                }

                if form == .end && hasCompletedAny {
                    QuietPillButton(
                        title: "Reset \(city.name)",
                        systemImage: "arrow.counterclockwise",
                        action: onResetCity
                    )
                    .padding(.top, 2)
                }
            }
        } else if activeQuest != nil {
            Button(action: onViewActive) {
                HStack(spacing: 8) {
                    Image(systemName: "bookmark.fill")
                    Text("View Active Quest")
                }
                .primaryCapsule()
            }
            .buttonStyle(PressableButtonStyle())
        } else {
            Button(action: onResetCity) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise")
                    Text("Reset \(city.name)")
                }
                .primaryCapsule()
            }
            .buttonStyle(PressableButtonStyle())
        }
    }
}

private struct SecondaryPillButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.subheadline)
            .fontWeight(.medium)
            .foregroundStyle(Color("AppPrimaryText"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            // Static stroke, not glass — glass misbehaves on a card
            // that moves while being swiped.
            .background(
                Capsule().strokeBorder(Color("AppSecondaryText").opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(PressableButtonStyle())
    }
}

private struct QuietPillButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.footnote)
            .fontWeight(.medium)
            .foregroundStyle(Color("AppPrimaryText"))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                Capsule().fill(Color("AppPrimary").opacity(0.22))
            )
        }
        .buttonStyle(PressableButtonStyle())
    }
}

private struct SwipeCue: View {
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Text(text)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(Color("AppPrimaryText"))

            Image(systemName: "arrow.left")
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundStyle(Color("AppPrimary"))
                .phaseAnimator([false, true]) { view, phase in
                    view
                        .offset(x: phase ? -9 : 5)
                        .opacity(phase ? 1 : 0.45)
                } animation: { _ in
                    .easeInOut(duration: 1.1)
                }
        }
    }
}
