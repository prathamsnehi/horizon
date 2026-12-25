//
//  OnboardingFlowScreen.swift
//  horizon
//
//  4-screen onboarding flow:
//  Hero Unlock -> 2-Column Taste Grid -> Calibration -> Explore Area -> Live Map.
//

import SwiftData
import SwiftUI

struct OnboardingFlowScreen: View {
    let onFinished: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(WorldStore.self) private var worldStore
    @Environment(ExplorePrefetcher.self) private var prefetcher
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    @State private var model = OnboardingFlowScreenModel()
    @State private var step: Step = .hero

    private enum Step {
        case hero, tastes, calibration, area
    }

    var body: some View {
        ZStack {
            Color("AppBackground").ignoresSafeArea()

            switch step {
            case .hero:
                HeroUnlockStep(onContinue: { advance(to: .tastes) })
                    .transition(.opacity)

            case .tastes:
                TasteDeckStep(
                    model: model,
                    onBack: { advance(to: .hero) },
                    onContinue: { advance(to: .calibration) }
                )
                .transition(.opacity)

            case .calibration:
                CalibrationStep(
                    model: model,
                    onBack: { advance(to: .tastes) },
                    onContinue: { advance(to: .area) }
                )
                .transition(.opacity)

            case .area:
                ExploreAreaStep(
                    model: model,
                    onBack: { advance(to: .calibration) },
                    onStartExploring: finishOnboarding
                )
                .transition(.opacity)
            }
        }
    }

    private func advance(to next: Step) {
        if reducedMotion {
            step = next
        } else {
            withAnimation(.easeInOut(duration: 0.28)) {
                step = next
            }
        }
    }

    private func finishOnboarding() {
        guard let profile = model.saveProfile(in: modelContext) else { return }
        worldStore.refresh()

        if let coord = profile.exploreCoordinate, !profile.exploreAreaName.isEmpty {
            let target = AreaTarget(
                name: profile.exploreAreaName,
                latitude: coord.latitude,
                longitude: coord.longitude,
                searchRadiusMeters: profile.defaultMobilityRadiusMeters
            )
            Task {
                await prefetcher.ensureAreaReady(for: target, forceRefresh: false, worldStore: worldStore, context: modelContext)
                await prefetcher.refreshDailyLiveDropIfNeeded(for: target, worldStore: worldStore, context: modelContext)
            }
        }

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onFinished()
    }
}

struct OnboardingProgressBar: View {
    let currentStep: Int
    var totalSteps: Int = 3

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...totalSteps, id: \.self) { index in
                Capsule()
                    .fill(index <= currentStep ? Color("AppPrimary") : Color("AppSecondaryText").opacity(0.22))
                    .frame(height: 3.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(currentStep) of \(totalSteps)")
    }
}

#Preview {
    let container = PreviewSwiftData.container
    OnboardingFlowScreen(onFinished: {})
        .modelContainer(container)
        .environment(WorldStore(container: container))
        .environment(ExplorePrefetcher())
}
