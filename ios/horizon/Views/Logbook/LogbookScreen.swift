//
//  LogbookScreen.swift
//  horizon
//
//  Tab 3 — calendar-day grouped archive of unlocked Sidequests, quiet world
//  stats, Map deep-links, and the single Settings entry point.
//

import SwiftData
import SwiftUI

struct LogbookScreen: View {
    @Binding var path: [Quest]
    let onShowOnMap: (Quest) -> Void
    let onExplore: () -> Void

    @Environment(WorldStore.self) private var worldStore
    @Environment(\.modelContext) private var modelContext

    @State private var showSettingsSheet = false
    @State private var pendingReset = false

    private var completed: [Quest] { worldStore.completedQuests }

    private var uniqueStatesCount: Int {
        Set(completed.compactMap(\.admin1Code)).count
    }

    private var uniqueCountriesCount: Int {
        Set(completed.compactMap(\.countryCode)).count
    }

    private struct DaySection: Identifiable {
        let day: Date
        let quests: [Quest]
        var id: Date { day }
    }

    private var daySections: [DaySection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: completed) { quest in
            calendar.startOfDay(for: quest.completedAt ?? quest.updatedAt)
        }
        return grouped
            .map { DaySection(day: $0.key, quests: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if completed.isEmpty {
                    ContentUnavailableView {
                        Label("Your first memory", systemImage: "book.closed")
                    } description: {
                        Text("Add a photo to a Sidequest to unlock the place and remember your visit here.")
                    } actions: {
                        Button("Find a Sidequest", action: onExplore)
                            .buttonStyle(.borderedProminent)
                            .foregroundStyle(Color("AppOnPrimary"))
                    }
                } else {
                    List {
                        statsBar
                            .listRowBackground(Color.clear)
                        ForEach(daySections) { section in
                            Section(formatDayHeader(section.day)) {
                                ForEach(section.quests, id: \.id) { quest in
                                    NavigationLink(value: quest) { TimelineQuestRow(quest: quest) }
                                        .swipeActions(edge: .leading) {
                                            Button("Show on Map", systemImage: "map") { onShowOnMap(quest) }
                                        }
                                        .contextMenu {
                                            Button("Show on Map", systemImage: "map") { onShowOnMap(quest) }
                                        }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Logbook")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if worldStore.profile != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showSettingsSheet = true
                        } label: {
                            Image(systemName: "gearshape")
                                .foregroundStyle(Color("AppPrimaryText"))
                        }
                        .accessibilityLabel("Settings")
                    }
                }
            }
            .navigationDestination(for: Quest.self) { quest in
                CompletedQuestDetailScreen(quest: quest, onShowOnMap: { onShowOnMap(quest) })
            }
            .sheet(isPresented: $showSettingsSheet, onDismiss: {
                if pendingReset {
                    pendingReset = false
                    LocalDataReset.wipe(context: modelContext)
                    worldStore.refresh()
                }
            }) {
                if let profile = worldStore.profile {
                    SettingsScreen(profile: profile, onRequestReset: { pendingReset = true })
                }
            }
        }
    }

    private var statsBar: some View {
        HStack(spacing: 8) {
            statItem(value: completed.count, label: completed.count == 1 ? "Spot" : "Spots")
            if uniqueStatesCount > 0 {
                Text("·").foregroundStyle(Color("AppSecondaryText"))
                statItem(value: uniqueStatesCount, label: uniqueStatesCount == 1 ? "State" : "States")
            }
            if uniqueCountriesCount > 0 {
                Text("·").foregroundStyle(Color("AppSecondaryText"))
                statItem(value: uniqueCountriesCount, label: uniqueCountriesCount == 1 ? "Country" : "Countries")
            }
        }
        .font(.subheadline)
    }

    private func statItem(value: Int, label: String) -> some View {
        HStack(spacing: 4) {
            Text("\(value)")
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(Color("AppPrimaryText"))
            Text(label)
                .foregroundStyle(Color("AppSecondaryText"))
        }
    }

    private func formatDayHeader(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

#Preview {
    let container = PreviewSwiftData.container
    LogbookScreen(path: .constant([]), onShowOnMap: { _ in }, onExplore: {})
        .modelContainer(container)
        .environment(WorldStore(container: container))
}
