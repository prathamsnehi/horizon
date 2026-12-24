//
//  OnboardingFlowScreen.swift
//  horizon
//
//  4-screen kinetic onboarding router:
//  Hero Unlock -> 8-Card Taste Deck -> Calibration -> Explore Area -> Live Map.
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
            AmbientBackground()

            switch step {
            case .hero:
                HeroUnlockStep(onContinue: { advance(to: .tastes) })
                    .transition(.opacity)

            case .tastes:
                TasteDeckStep(
                    model: model,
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
            withAnimation(.easeInOut(duration: 0.32)) {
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
            // Kick off background 6-card curation & daily Live Drop without blocking map entry!
            Task {
                await prefetcher.ensureAreaReady(for: target, forceRefresh: false, worldStore: worldStore, context: modelContext)
                await prefetcher.refreshDailyLiveDropIfNeeded(for: target, worldStore: worldStore, context: modelContext)
            }
        }

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onFinished()
    }
}

#Preview {
    let container = PreviewSwiftData.container
    OnboardingFlowScreen(onFinished: {})
        .modelContainer(container)
        .environment(WorldStore(container: container))
        .environment(ExplorePrefetcher())
}
