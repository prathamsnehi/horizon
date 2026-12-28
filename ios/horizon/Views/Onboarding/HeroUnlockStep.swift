//
//  HeroUnlockStep.swift
//  horizon
//
//  Screen 1 — Interactive "Tap to Unlock" Hero.
//  Loads a real 3D satellite MKMapSnapshotter plate (with an instant dark-earth
//  0 ms fallback) behind Horizon's real Discovery.metal fog-reveal wave.
//

import CoreLocation
import MapKit
import SwiftUI

struct HeroUnlockStep: View {
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var unlocked = false
    @State private var revealStart: Date?
    @State private var satellitePlate: UIImage?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if !unlocked {
                    Button("Skip") { onContinue() }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color("AppSecondaryText"))
                }
            }
            .frame(height: 32)
            .padding(.horizontal, 24)
            .padding(.top, 12)

            Spacer(minLength: 12)

            interactiveMapPlate
                .frame(maxWidth: .infinity)
                .frame(minHeight: 140, idealHeight: 360, maxHeight: 360)
                .padding(.horizontal, 20)

            Spacer(minLength: 20)

            VStack(spacing: 10) {
                Text(unlocked ? "Every place leaves a mark." : "Unlock your world.")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText())

                Text(unlocked
                     ? "Find Sidequests in Explore or tap a dark spot on the map. Add a photo from your visit to unlock it."
                     : "Your map starts dark. Tap the pin above to clear the fog.")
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
                    Text(unlocked ? "Continue" : "Tap to Unlock")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Color("AppPrimary"))
            .foregroundStyle(Color("AppOnPrimary"))
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .task {
            satellitePlate = await Self.loadSatellitePlate()
        }
    }

    private var interactiveMapPlate: some View {
        GeometryReader { geo in
            let size = geo.size
            let pinPoint = CGPoint(x: size.width * 0.5, y: size.height * 0.48)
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
                    // Instant 0 ms dark twilight-earth fallback
                    LinearGradient(
                        colors: [
                            Color(red: 0.071, green: 0.102, blue: 0.129),
                            Color(red: 0.094, green: 0.125, blue: 0.149)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    if let satellitePlate {
                        Image(uiImage: satellitePlate)
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: size.height)
                            .clipped()
                            .transition(.opacity)
                    }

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

                    // Interactive Pin -> Memory Photo Thumbnail Morph
                    Button(action: triggerUnlock) {
                        if unlocked {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(.white)
                                    .frame(width: 54, height: 54)
                                    .shadow(color: .black.opacity(0.42), radius: 10, y: 4)
                                Image("sunset-sample")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 48, height: 48)
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }
                            .transition(.scale.combined(with: .opacity))
                        } else {
                            ZStack {
                                Circle()
                                    .stroke(Color("AppPrimary").opacity(0.45), lineWidth: 2)
                                    .frame(width: 58, height: 58)
                                    .scaleEffect(reducedMotion ? 1 : 1.16)
                                    .opacity(reducedMotion ? 0.5 : 0.4)

                                Circle()
                                    .fill(Color("AppPrimary"))
                                    .frame(width: 40, height: 40)
                                    .overlay(
                                        Image(systemName: "flag.fill")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(Color(white: 0.07))
                                    )
                                    .shadow(color: Color("AppPrimary").opacity(0.55), radius: 10)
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
                            .background(.black.opacity(0.62), in: Capsule())
                            .position(x: pinPoint.x, y: pinPoint.y + 50)
                            .allowsHitTesting(false)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(Color("AppPrimary").opacity(unlocked ? 0.35 : 0.16), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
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
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private static func loadSatellitePlate() async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
        options.size = CGSize(width: 390, height: 360)
        options.camera = MKMapCamera(
            lookingAtCenter: CLLocationCoordinate2D(latitude: 41.8826, longitude: -87.6226),
            fromDistance: 1_100,
            pitch: 48,
            heading: 0
        )
        let snapshotter = MKMapSnapshotter(options: options)
        let snapshot = try? await snapshotter.start()
        return snapshot?.image
    }
}
