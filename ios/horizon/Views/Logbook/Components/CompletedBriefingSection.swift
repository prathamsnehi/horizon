//
//  CompletedBriefingSection.swift
//  horizon
//
//  The original Sidequest prompt, optional context, and categories.
//

import SwiftUI

struct CompletedBriefingSection: View {
    let quest: Quest

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sidequest")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("AppSecondaryText"))

            Text(quest.actionDescription)
                .font(.subheadline)
                .lineSpacing(4)
                .foregroundStyle(Color("AppPrimaryText"))

            if !quest.whyHere.isEmpty {
                Text(quest.whyHere)
                    .font(.footnote)
                    .foregroundStyle(Color("AppSecondaryText"))
            }

            if let perceived = quest.perceivedBoldness {
                Text("Felt \(perceived.displayName.lowercased())")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color("AppSecondaryText"))
            }

            if !quest.categories.isEmpty {
                Text(quest.categories.formatted(.list(type: .and)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
