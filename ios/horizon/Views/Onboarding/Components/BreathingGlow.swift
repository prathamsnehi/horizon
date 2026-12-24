//
//  BreathingGlow.swift
//  horizon
//
//  Calm ambient radial glow for onboarding and sculpted loading states.
//  Honors accessibilityReduceMotion cleanly.
//

import SwiftUI

struct BreathingGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        ZStack {
            AmbientBackground()

            if reducedMotion {
                RadialGradient(
                    colors: [Color("AppPrimary").opacity(0.12), .clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 440
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let phase = (sin(t * 0.6) + 1) / 2

                    RadialGradient(
                        colors: [Color("AppPrimary").opacity(0.09 + 0.06 * phase), .clear],
                        center: .topTrailing,
                        startRadius: 0,
                        endRadius: 420 + 60 * phase
                    )
                    .ignoresSafeArea()
                }
                .allowsHitTesting(false)
            }
        }
    }
}
