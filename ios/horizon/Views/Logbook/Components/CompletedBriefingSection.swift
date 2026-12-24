//
//  CompletedBriefingSection.swift
//  horizon
//
//  The original Sidequest prompt, why-here note, and tags.
//

import SwiftUI

struct CompletedBriefingSection: View {
    let quest: Quest
    var number: String = "04"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "The Sidequest", color: Color("AppPrimary"), number: number)

            Text(quest.actionDescription)
                .font(.body)
                .lineSpacing(5)
                .foregroundStyle(Color("AppPrimaryText"))

            if !quest.whyHere.isEmpty {
                Text(quest.whyHere)
                    .font(.subheadline)
                    .foregroundStyle(Color("AppSecondaryText"))
            }

            if let perceived = quest.perceivedBoldness {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(Color("AppPrimary"))
                    Text("Felt \(perceived.displayName.lowercased())")
                        .foregroundStyle(Color("AppSecondaryText"))
                }
                .font(.footnote.weight(.medium))
            }

            CategoryChips(categories: quest.categories)
        }
    }
}
