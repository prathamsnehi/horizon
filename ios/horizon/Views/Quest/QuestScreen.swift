//
//  QuestScreen.swift
//  horizon
//
//  Opened from Map — the single active quest, or an empty state pointing to Explore.
//

import SwiftUI
import SwiftData

struct QuestScreen: View {
    @Binding var selectedTab: MainTabView.AppTab
    let onQuestCompleted: (Quest) -> Void
    @Query private var quests: [Quest]

    private var activeQuest: Quest? {
        quests.first { $0.status == .active }
    }

    var body: some View {
        if let quest = activeQuest {
            ActiveQuestView(
                quest: quest,
                selectedTab: $selectedTab,
                onQuestCompleted: onQuestCompleted
            )
        } else {
            EmptyQuestView(selectedTab: $selectedTab)
        }
    }
}


#Preview {
    QuestScreen(selectedTab: .constant(.map), onQuestCompleted: { _ in })
        .modelContainer(PreviewSwiftData.container)
}
