//
//  LogbookScreen.swift
//  horizon
//
//  Tab 3 — visual timeline of unlocked Sidequests & world exploration stats.
//  Reads from indexed WorldStore (zero unfiltered @Query).
//

import SwiftData
import SwiftUI

struct LogbookScreen: View {
    @Binding var path: [Quest]

    @Environment(WorldStore.self) private var worldStore

    private var completed: [Quest] { worldStore.completedQuests }

    private var uniqueStatesCount: Int {
        Set(completed.compactMap(\.admin1Code)).count
    }

    private var uniqueCountriesCount: Int {
        Set(completed.compactMap(\.countryCode)).count
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AmbientBackground()

                if completed.isEmpty {
                    LogbookEmptyView()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            LogbookHeader(
                                spotCount: completed.count,
                                stateCount: uniqueStatesCount,
                                countryCount: uniqueCountriesCount
                            )
                            .padding(.bottom, 28)

                            ForEach(Array(completed.enumerated()), id: \.element.id) { index, quest in
                                Button {
                                    path.append(quest)
                                } label: {
                                    TimelineQuestRow(quest: quest, isLast: index == completed.count - 1)
                                }
                                .buttonStyle(PressableButtonStyle())
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 16)
                        .padding(.bottom, 40)
                    }
                }
            }
            .navigationDestination(for: Quest.self) { quest in
                CompletedQuestDetailScreen(quest: quest)
            }
        }
    }
}

private struct LogbookHeader: View {
    let spotCount: Int
    let stateCount: Int
    let countryCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "The Logbook", color: Color("AppPrimary"))

            Text("Places you've unlocked.")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))

            HStack(spacing: 12) {
                statPill(value: spotCount, label: spotCount == 1 ? "Spot" : "Spots")
                if stateCount > 0 {
                    statPill(value: stateCount, label: stateCount == 1 ? "State" : "States")
                }
                if countryCount > 0 {
                    statPill(value: countryCount, label: countryCount == 1 ? "Country" : "Countries")
                }
            }
            .padding(.top, 2)
        }
    }

    private func statPill(value: Int, label: String) -> some View {
        HStack(spacing: 5) {
            Text("\(value)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Color("AppPrimary"))
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color("AppSecondaryText"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color("AppSurface"), in: Capsule())
    }
}

#Preview {
    let container = PreviewSwiftData.container
    LogbookScreen(path: .constant([]))
        .modelContainer(container)
        .environment(WorldStore(container: container))
}
