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

    @Query private var quests: [Quest]

    @State private var selectedTab: AppTab = .map
    @State private var showingQuest = false
    @State private var mapSession = MapSession()

    // Owned here so Logbook preserves its navigation stack across tab switches.
    @State private var logbookPath: [Quest] = []

    private var activeQuest: Quest? {
        quests.first { $0.status == .active }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(AppTab.map.rawValue, systemImage: AppTab.map.icon, value: AppTab.map) {
                NavigationStack {
                    MapScreen(
                        model: mapSession.current,
                        hasActiveQuest: activeQuest != nil,
                        selectedTab: $selectedTab,
                        openQuest: openQuest
                    )
                    .id(mapSession.current.city.id)
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(isPresented: $showingQuest) {
                        QuestScreen(
                            selectedTab: $selectedTab,
                            onQuestCompleted: completeQuest
                        )
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar(.visible, for: .navigationBar)
                        .toolbarBackground(.hidden, for: .navigationBar)
                    }
                }
            }

            Tab(AppTab.explore.rawValue, systemImage: AppTab.explore.icon, value: AppTab.explore) {
                ExploreScreen(mapSession: mapSession, onQuestActivated: openQuest)
            }

            Tab(AppTab.logbook.rawValue, systemImage: AppTab.logbook.icon, value: AppTab.logbook) {
                LogbookScreen(path: $logbookPath)
            }
        }
        .tint(Color("AppPrimary"))
        .onChange(of: activeQuest?.mapQuestID, initial: true) { _, mapQuestID in
            mapSession.syncActiveFromStore(mapQuestID)
        }
        .onChange(of: selectedTab) {
            if selectedTab != .map { showingQuest = false }
        }
    }

    private func openQuest() {
        selectedTab = .map
        showingQuest = true
    }

    private func completeQuest(_ quest: Quest) {
        mapSession.completeActive(mapQuestID: quest.mapQuestID)
        showingQuest = false
        selectedTab = .map
    }
}

#Preview {
    MainTabView()
        .modelContainer(PreviewSwiftData.container)
}
