import SwiftUI

struct ActiveQuestsList: View {
    let onSelect: (Quest) -> Void

    @Environment(WorldStore.self) private var worldStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !worldStore.activeQuests.isEmpty {
                    Section("Pinned") { rows(worldStore.activeQuests) }
                }
                if !worldStore.liveDrops.isEmpty {
                    Section("Today’s Live Drop") { rows(worldStore.liveDrops) }
                }
            }
            .navigationTitle("On Your Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(.primary)
    }

    private func rows(_ quests: [Quest]) -> some View {
        ForEach(quests, id: \.id) { quest in
            Button {
                onSelect(quest)
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(quest.title).font(.headline)
                        Text(quest.placeDisplayName).font(.subheadline).foregroundStyle(.secondary)
                        if quest.isLiveDrop {
                            TimelineView(.periodic(from: .now, by: 60)) { _ in
                                Text(quest.liveCountdownText ?? "").font(.caption)
                            }
                        }
                    }
                } icon: {
                    Image(systemName: quest.isLiveDrop ? "bolt.circle.fill" : "flag.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color("AppOnPrimary"), Color("AppPrimary"))
                        .font(.title)
                }
            }
        }
    }
}
