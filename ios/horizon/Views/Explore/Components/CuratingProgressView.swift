//
//  CuratingProgressView.swift
//  horizon
//
//  Minimalistic, premium hairline progress bar for rare live waits.
//  Accepts `startedAt` so opening Explore halfway through a silent pre-fetch
//  starts already partway filled instead of resetting to 0%. Honors Reduce Motion.
//

import SwiftUI

struct CuratingProgressView: View {
    let startedAt: Date
    let isComplete: Bool

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var progress: CGFloat = 0.08
    @State private var messageIndex = 0

    private let messages = [
        "Scouting real places nearby…",
        "Balancing must-sees & local finds…",
        "Sizing your unlock pockets…",
        "Putting the finishing touches…"
    ]

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color("AppSecondaryText").opacity(0.14))

                GeometryReader { geo in
                    Capsule()
                        .fill(Color("AppPrimary"))
                        .frame(width: max(8, geo.size.width * progress))
                }
            }
            .frame(height: 3.5)

            Text(messages[messageIndex])
                .font(.footnote)
                .foregroundStyle(Color("AppSecondaryText"))
                .contentTransition(.opacity)
                .animation(reducedMotion ? nil : .easeInOut(duration: 0.25), value: messageIndex)
        }
        .onAppear {
            let elapsed = max(0, Date.now.timeIntervalSince(startedAt))
            let initial = min(0.84, max(0.08, 1.0 - exp(-elapsed / 3.8)))
            progress = CGFloat(initial)
            messageIndex = min(messages.count - 1, Int(elapsed / 2.2))

            if !isComplete {
                let remaining = max(1.5, 8.0 - elapsed)
                if reducedMotion {
                    progress = 0.72
                } else {
                    withAnimation(.timingCurve(0.12, 0.82, 0.2, 1.0, duration: remaining)) {
                        progress = 0.92
                    }
                }
            } else {
                progress = 1.0
            }
        }
        .onChange(of: isComplete) { _, complete in
            guard complete else { return }
            if reducedMotion {
                progress = 1.0
            } else {
                withAnimation(.easeOut(duration: 0.3)) {
                    progress = 1.0
                }
            }
        }
        .task {
            while !Task.isCancelled && messageIndex < messages.count - 1 {
                try? await Task.sleep(for: .seconds(2.2))
                if isComplete { break }
                messageIndex += 1
            }
        }
    }
}
