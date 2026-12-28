//
//  OnboardingFlowScreen.swift
//  horizon
//
//  4-screen onboarding flow:
//  Hero Unlock -> Interests -> Calibration -> Explore Area -> Live Map.
//

import SwiftData
import SwiftUI

struct OnboardingFlowScreen: View {
    let onFinished: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(WorldStore.self) private var worldStore
    @Environment(ExplorePrefetcher.self) private var prefetcher
    @State private var model = OnboardingFlowScreenModel()
    @State private var path: [Step] = []

    private enum Step: Hashable {
        case tastes, calibration, area
    }

    var body: some View {
        NavigationStack(path: $path) {
            HeroUnlockStep { path.append(.tastes) }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .tastes:
                        TasteDeckStep(model: model) { path.append(.calibration) }
                    case .calibration:
                        CalibrationStep(model: model) { path.append(.area) }
                    case .area:
                        ExploreAreaStep(model: model, onStartExploring: finishOnboarding)
                    }
                }
        }
        .tint(.primary)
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

struct ContinueButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Continue").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(Color("AppPrimary"))
        .foregroundStyle(Color("AppOnPrimary"))
        .padding()
        .background(.bar)
    }
}

#Preview {
    let container = PreviewSwiftData.container
    OnboardingFlowScreen(onFinished: {})
        .modelContainer(container)
        .environment(WorldStore(container: container))
        .environment(ExplorePrefetcher())
}
