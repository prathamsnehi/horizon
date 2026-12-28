//
//  MainTabView.swift
//  horizon
//
//  3-tab root shell: Map (home) · Explore (6-card deck) · Logbook (memories).
//  Zero unfiltered @Query — all views read indexed snapshots from WorldStore.
//

import SwiftData
import SwiftUI

struct MainTabView: View {
    enum AppTab: String, CaseIterable {
        case map = "Map"
        case explore = "Explore"
        case logbook = "Logbook"

        var icon: String {
            switch self {
            case .map: "map.fill"
            case .explore: "safari.fill"
            case .logbook: "book.closed.fill"
            }
        }
    }

    @Environment(WorldStore.self) private var worldStore
    @Environment(ExplorePrefetcher.self) private var prefetcher
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    @State private var selectedTab: AppTab = .map
    @State private var mapModel = MapScreenModel()
    @State private var mapPath: [Quest] = []
    @State private var logbookPath: [Quest] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(AppTab.map.rawValue, systemImage: AppTab.map.icon, value: AppTab.map) {
                NavigationStack(path: $mapPath) {
                    MapScreen(
                        model: mapModel,
                        selectedTab: $selectedTab,
                        onOpenMemory: { quest in mapPath.append(quest) }
                    )
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Quest.self) { quest in
                        CompletedQuestDetailScreen(quest: quest, onShowOnMap: nil)
                    }
                }
            }

            Tab(AppTab.explore.rawValue, systemImage: AppTab.explore.icon, value: AppTab.explore) {
                ExploreScreen(
                    mapModel: mapModel,
                    onOpenMap: {
                        mapPath.removeAll()
                        selectedTab = .map
                    },
                    onGo: { quest in
                        mapPath.removeAll()
                        mapModel.pendingFocusQuestID = quest.id
                        selectedTab = .map
                    }
                )
            }

            Tab(AppTab.logbook.rawValue, systemImage: AppTab.logbook.icon, value: AppTab.logbook) {
                LogbookScreen(
                    path: $logbookPath,
                    onShowOnMap: { quest in showQuestOnMap(quest) },
                    onExplore: { selectedTab = .explore }
                )
            }
        }
        .tint(Color("AppPrimary"))
        .task {
            warmHomeArea()
        }
        .onChange(of: worldStore.profile?.exploreAreaName) {
            warmHomeArea()
        }
    }

    private func showQuestOnMap(_ quest: Quest) {
        mapPath.removeAll()
        mapModel.pendingFocusQuestID = nil
        logbookPath.removeAll()
        selectedTab = .map
        mapModel.selectedPinID = nil
        mapModel.tappedDimCoordinate = nil
        mapModel.focusPin(at: quest.coordinate, offsetForCard: false, reducedMotion: reducedMotion)
    }

    private func warmHomeArea() {
        guard let profile = worldStore.profile,
              let coord = profile.exploreCoordinate,
              !profile.exploreAreaName.isEmpty else { return }

        let target = AreaTarget(
            name: profile.exploreAreaName,
            latitude: coord.latitude,
            longitude: coord.longitude,
            searchRadiusMeters: profile.defaultMobilityRadiusMeters
        )
        prefetcher.scheduleDebouncedPrefetch(for: target, worldStore: worldStore, context: modelContext)
        Task {
            await prefetcher.refreshDailyLiveDropIfNeeded(for: target, worldStore: worldStore, context: modelContext)
        }
    }
}

#Preview {
    let container = PreviewSwiftData.container
    MainTabView()
        .modelContainer(container)
        .environment(WorldStore(container: container))
        .environment(ExplorePrefetcher())
}
