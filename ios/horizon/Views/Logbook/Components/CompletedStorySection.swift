//
//  CompletedStorySection.swift
//  horizon
//
//  Borderless journal entry in read mode (omitted when empty); crisp inline
//  editor in Edit mode.
//

import SwiftUI

struct CompletedStorySection: View {
    @Bindable var quest: Quest
    let isEditing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isEditing {
                Text("Journal")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("AppSecondaryText"))

                TextField("Write a memory…", text: journalBinding, axis: .vertical)
                    .font(.body)
                    .foregroundStyle(Color("AppPrimaryText"))
                    .lineLimit(3...20)
                    .padding(14)
                    .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color("AppPrimary").opacity(0.45), lineWidth: 1)
                    )
            } else if let journal = quest.journalEntry, !journal.isEmpty {
                Text(journal)
                    .font(.body)
                    .lineSpacing(5)
                    .foregroundStyle(Color("AppPrimaryText"))
            }
        }
    }

    private var journalBinding: Binding<String> {
        Binding(
            get: { quest.journalEntry ?? "" },
            set: { newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                quest.updateJournalEntry(trimmed.isEmpty ? nil : newValue)
            }
        )
    }
}
