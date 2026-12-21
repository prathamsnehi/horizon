//
//  MainTabView.swift
//  horizon
//

import SwiftUI
import SwiftData

struct MainTabView: View {
    enum AppTab: String, CaseIterable {
        case map = "Map"
        case explore = "Explore"
        case logbook = "Logbook"

        var icon: String {
            switch self {
            case .map: "map.fill"
            case .explore: "globe.americas.fill"
            case .logbook: "book.closed"
            }
        }
    }

    @State private var selectedTab: AppTab = .map
    @State private var showingQuest = false
    @State private var mapModel = MapScreenModel()
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    // Owned here so completing a quest in QuestScreen can deep-link into the Logbook.
    @State private var logbookPath: [Quest] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(AppTab.map.rawValue, systemImage: AppTab.map.icon, value: AppTab.map) {
                NavigationStack {
                    MapScreen(model: mapModel, selectedTab: $selectedTab, openQuest: openQuest)
                        .toolbar(.hidden, for: .tabBar)
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(isPresented: $showingQuest) {
                            QuestScreen(selectedTab: $selectedTab, logbookPath: $logbookPath)
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbar(.visible, for: .navigationBar, .tabBar)
                                .toolbarBackground(.hidden, for: .navigationBar)
                        }
                }
            }

            Tab(AppTab.explore.rawValue, systemImage: AppTab.explore.icon, value: AppTab.explore) {
                ExploreScreen(onQuestActivated: openQuest)
            }

            Tab(AppTab.logbook.rawValue, systemImage: AppTab.logbook.icon, value: AppTab.logbook) {
                LogbookScreen(path: $logbookPath)
            }
        }
        .tint(Color("AppPrimary"))
        .onChange(of: selectedTab) {
            if selectedTab != .map { showingQuest = false }
        }
        // Keep the simulated walk alive while another screen is visible.
        .task(id: mapModel.active) {
            if let quest = mapModel.active {
                await mapModel.travel(to: quest, reducedMotion: reducedMotion)
            }
        }
    }

    private func openQuest() {
        selectedTab = .map
        showingQuest = true
    }
}

#Preview {
    MainTabView()
        .modelContainer(PreviewSwiftData.container)
}
