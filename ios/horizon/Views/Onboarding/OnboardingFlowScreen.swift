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
        guard model.saveProfile(in: modelContext) != nil else { return }
        worldStore.refresh()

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
