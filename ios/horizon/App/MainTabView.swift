//
//  MainTabView.swift
//  horizon
//

import SwiftUI
import SwiftData

struct MainTabView: View {
    enum AppTab: Hashable {
        case map, explore, logbook
    }

    @State private var selectedTab: AppTab = .map
    @State private var showingQuest = false
    @State private var mapModel = MapScreenModel()
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    // Owned here so completing a quest in QuestScreen can deep-link into the Logbook.
    @State private var logbookPath: [Quest] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Map", systemImage: "map.fill", value: AppTab.map) {
                NavigationStack {
                    MapScreen(model: mapModel, openQuest: openQuest)
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(isPresented: $showingQuest) {
                            QuestScreen(selectedTab: $selectedTab, logbookPath: $logbookPath)
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbar(.visible, for: .navigationBar)
                                .toolbarBackground(.hidden, for: .navigationBar)
                        }
                }
            }

            Tab("Explore", systemImage: "globe.americas.fill", value: AppTab.explore) {
                ExploreScreen(onQuestActivated: openQuest)
            }

            Tab("Logbook", systemImage: "book.closed", value: AppTab.logbook) {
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
