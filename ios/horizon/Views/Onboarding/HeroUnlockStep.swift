//
//  HeroUnlockStep.swift
//  horizon
//
//  Screen 1 — Interactive "Tap to Unlock" Hero.
//  Shows a dimmed aerial map plate with a pulsing peach pin. Tapping triggers
//  Horizon's real Discovery.metal 1.2s fog-reveal wave, illuminates the pocket,
//  pops a photo memory pin, and ticks the exploration counter up.
//

import SwiftUI

struct HeroUnlockStep: View {
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var unlocked = false
    @State private var revealStart: Date?
    @State private var percentLabel = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Eyebrow(text: "HORIZON", color: Color("AppPrimary"))
                Spacer()
                if !unlocked {
                    Button("Skip") { onContinue() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color("AppSecondaryText"))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)

            Spacer(minLength: 16)

            // Interactive Fog-Unlock Showcase Plate
            interactiveMapPlate
                .frame(maxWidth: .infinity)
                .frame(height: 360)
                .padding(.horizontal, 20)

            Spacer(minLength: 20)

            VStack(spacing: 12) {
                Text(unlocked ? "Every place leaves a mark." : "Unlock your world.")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText())

                Text(unlocked
                     ? "Complete real-world Sidequests with a photo to clear the fog, build your memory map, and grow your city, state, and global score."
                     : "Your map starts completely dark. Tap the glowing Sidequest pin above to see how unlocking works.")
                    .font(.body)
                    .foregroundStyle(Color("AppSecondaryText"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            .padding(.horizontal, 24)

            Spacer(minLength: 20)

            Button {
                if unlocked {
                    onContinue()
                } else {
                    triggerUnlock()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: unlocked ? "arrow.right" : "sparkles")
                    Text(unlocked ? "Pick Your Tastes" : "Tap to Unlock")
                }
                .primaryCapsule()
            }
            .buttonStyle(PressableButtonStyle())
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private var interactiveMapPlate: some View {
        GeometryReader { geo in
            let size = geo.size
            let pinPoint = CGPoint(x: size.width * 0.52, y: size.height * 0.48)
            let pocketRadius = min(size.width, size.height) * 0.34

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reducedMotion)) { timeline in
                let elapsed: Double = {
                    guard let start = revealStart else { return 0 }
                    return timeline.date.timeIntervalSince(start)
                }()
                let waveProgress: Double = {
                    guard unlocked else { return 0 }
                    if reducedMotion { return 1 }
                    return min(1.0, max(0.0, elapsed / 1.25))
                }()
                let isRevealing = unlocked && waveProgress < 1.0
                let pocketData: [Float] = (unlocked && !isRevealing)
                    ? [0, 0, Float(pocketRadius * 3.0), 1.73]
                    : [0, 0, 0, 0]
                let timePhase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) * 2.2

                ZStack {
                    // Stylized vibrant aerial city plate underneath the real fog shader
                    StylizedAerialPlate()

                    // Real Horizon GPU SDF Cloud Fog Shader (Discovery.metal -> cloudCover)
                    Rectangle()
                        .fill(.white)
                        .colorEffect(
                            ShaderLibrary.cloudCover(
                                .image(Image("FogDensity")),
                                .float2(pinPoint),
                                .float2(CGPoint.zero),
                                .float2(CGPoint(x: 3.0, y: 3.0)),
                                .float(0.0),
                                .float(timePhase),
                                .color(Color("CloudShadow")),
                                .color(Color("CloudHighlight")),
                                .float4(0.18, 0.27, 0.41, 0.62),
                                .float4(0.24, 0.19, 0.35, 0.51),
                                .float2(CGPoint.zero),
                                .float(isRevealing ? Float(pocketRadius * 3.0) : 0.0),
                                .float(1.73),
                                .float(isRevealing ? waveProgress : 0.0),
                                .color(Color("AppPrimary")),
                                .floatArray(pocketData)
                            )
                        )
                        .allowsHitTesting(false)

                    // Exploration % badge top-leading
                    VStack {
                        HStack {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color("AppPrimary"))
                                    .frame(width: 7, height: 7)
                                Text("DOWNTOWN · \(percentLabel)%")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .tracking(1.0)
                                    .foregroundStyle(.white)
                                    .contentTransition(.numericText())
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.62), in: Capsule())

                            Spacer()
                        }
                        Spacer()
                    }
                    .padding(14)

                    // Interactive Pin -> Memory Photo Thumbnail Morph
                    Button(action: triggerUnlock) {
                        if unlocked {
                            ZStack {
                                Circle()
                                    .fill(.white)
                                    .frame(width: 56, height: 56)
                                    .shadow(color: .black.opacity(0.42), radius: 10, y: 4)
                                Image("unfamiliar-town")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 50, height: 50)
                                    .clipShape(Circle())
                            }
                            .transition(.scale.combined(with: .opacity))
                        } else {
                            ZStack {
                                Circle()
                                    .stroke(Color("AppPrimary").opacity(0.5), lineWidth: 2)
                                    .frame(width: 60, height: 60)
                                    .scaleEffect(reducedMotion ? 1 : 1.18)
                                    .opacity(reducedMotion ? 0.5 : 0.4)

                                Circle()
                                    .fill(Color("AppPrimary"))
                                    .frame(width: 40, height: 40)
                                    .overlay(
                                        Image(systemName: "sparkles")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(.black)
                                    )
                                    .shadow(color: Color("AppPrimary").opacity(0.6), radius: 12)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .position(pinPoint)
                    .accessibilityLabel(unlocked ? "Unlocked memory pin" : "Tap to unlock Sidequest")

                    if !unlocked {
                        Text("Tap the pin")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.68), in: Capsule())
                            .position(x: pinPoint.x, y: pinPoint.y + 52)
                            .allowsHitTesting(false)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(Color("AppPrimary").opacity(unlocked ? 0.45 : 0.18), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.28), radius: 22, y: 10)
            .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .onTapGesture {
                if !unlocked { triggerUnlock() }
            }
        }
    }

    private func triggerUnlock() {
        guard !unlocked else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        revealStart = .now
        withAnimation(reducedMotion ? .easeInOut(duration: 0.35) : .spring(response: 0.5, dampingFraction: 0.78)) {
            unlocked = true
        }
        Task {
            for target in [4, 9, 14] {
                try? await Task.sleep(for: .milliseconds(reducedMotion ? 60 : 220))
                withAnimation(.easeOut(duration: 0.2)) {
                    percentLabel = target
                }
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

/// Rich dark-emerald & warm-amber aerial map motif rendered cleanly on-device
/// behind the real Discovery.metal fog shader (zero network wait on launch).
private struct StylizedAerialPlate: View {
    var body: some View {
        Canvas { ctx, size in
            // Warm sunlit twilight satellite base
            let bg = Gradient(colors: [
                Color(red: 0.16, green: 0.25, blue: 0.29),
                Color(red: 0.22, green: 0.30, blue: 0.26),
                Color(red: 0.27, green: 0.24, blue: 0.21)
            ])
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(bg, startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height))
            )

            // Winding river band
            var river = Path()
            river.move(to: CGPoint(x: -20, y: size.height * 0.72))
            river.addCurve(
                to: CGPoint(x: size.width + 20, y: size.height * 0.22),
                control1: CGPoint(x: size.width * 0.34, y: size.height * 0.65),
                control2: CGPoint(x: size.width * 0.62, y: size.height * 0.28)
            )
            ctx.stroke(river, with: .color(Color(red: 0.14, green: 0.36, blue: 0.48).opacity(0.85)), lineWidth: 34)

            // Park green pockets
            let parks = [
                CGRect(x: size.width * 0.32, y: size.height * 0.30, width: 92, height: 64),
                CGRect(x: size.width * 0.56, y: size.height * 0.50, width: 84, height: 58)
            ]
            for rect in parks {
                ctx.fill(Path(roundedRect: rect, cornerRadius: 18), with: .color(Color(red: 0.24, green: 0.46, blue: 0.31).opacity(0.75)))
            }

            // Crisp urban avenue grid
            var roads = Path()
            for idx in 1..<8 {
                let x = size.width * CGFloat(idx) / 8.0
                roads.move(to: CGPoint(x: x, y: 0))
                roads.addLine(to: CGPoint(x: x, y: size.height))
            }
            for idx in 1..<7 {
                let y = size.height * CGFloat(idx) / 7.0
                roads.move(to: CGPoint(x: 0, y: y))
                roads.addLine(to: CGPoint(x: size.width, y: y))
            }
            ctx.stroke(roads, with: .color(Color.white.opacity(0.16)), lineWidth: 1.2)

            // Warm golden streetlights glow near center
            let center = CGPoint(x: size.width * 0.52, y: size.height * 0.48)
            let glow = Gradient(colors: [
                Color("AppPrimary").opacity(0.35),
                Color("AppPrimary").opacity(0.0)
            ])
            ctx.fill(
                Path(ellipseIn: CGRect(x: center.x - 130, y: center.y - 130, width: 260, height: 260)),
                with: .radialGradient(glow, center: center, startRadius: 8, endRadius: 130)
            )
        }
    }
}
