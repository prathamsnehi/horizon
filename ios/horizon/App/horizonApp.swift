//
//  horizonApp.swift
//  horizon
//
//  App entry point: configures Firebase Auth/App Check, CloudKit-backed
//  SwiftData (Quest, QuestPhoto, UserProfile), and root WorldStore +
//  ExplorePrefetcher injection.
//

import FirebaseAppCheck
import FirebaseCore
import SwiftData
import SwiftUI

@main
struct horizonApp: App {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @Environment(\.scenePhase) private var scenePhase

    let sharedContainer: ModelContainer
    @State private var worldStore: WorldStore
    @State private var prefetcher = ExplorePrefetcher()

    init() {
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(HorizonAppCheckProviderFactory())
        #endif
        FirebaseApp.configure()

        let schema = Schema([
            Quest.self,
            QuestPhoto.self,
            UserProfile.self
        ])

        let modelConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .automatic
        )

        let container: ModelContainer
        do {
            container = try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        self.sharedContainer = container
        self._worldStore = State(initialValue: WorldStore(container: container))
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if hasCompletedOnboarding {
                    MainTabView()
                } else {
                    OnboardingFlowScreen(onFinished: {
                        withAnimation(.easeInOut(duration: 0.4)) {
                            hasCompletedOnboarding = true
                        }
                    })
                }
            }
            .environment(worldStore)
            .environment(prefetcher)
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                worldStore.refresh()
                if hasCompletedOnboarding, let profile = worldStore.profile, let coord = profile.exploreCoordinate {
                    let target = AreaTarget(
                        name: profile.exploreAreaName,
                        latitude: coord.latitude,
                        longitude: coord.longitude,
                        searchRadiusMeters: profile.defaultMobilityRadiusMeters
                    )
                    Task {
                        await prefetcher.ensureAreaReady(for: target, forceRefresh: false, worldStore: worldStore, context: sharedContainer.mainContext)
                        await prefetcher.refreshDailyLiveDropIfNeeded(for: target, worldStore: worldStore, context: sharedContainer.mainContext)
                    }
                }
            }
        }
        .modelContainer(sharedContainer)
    }
}

/// App Attest for release builds (falls back per Firebase defaults).
final class HorizonAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        AppAttestProvider(app: app)
    }
}
