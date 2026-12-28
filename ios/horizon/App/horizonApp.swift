//
//  horizonApp.swift
//  horizon
//
//  App entry point: configures Firebase Auth, CloudKit-backed SwiftData
//  (Quest, QuestPhoto, UserProfile), and root WorldStore + ExplorePrefetcher.
//  TODO(pre-prod): Re-enable Firebase App Check (AppAttestProvider / Debug)
//  before production release (tracked in docs/todo.md).
//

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
            }
        }
        .modelContainer(sharedContainer)
    }
}
