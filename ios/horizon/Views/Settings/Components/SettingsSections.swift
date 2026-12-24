//
//  SettingsSections.swift
//  horizon
//
//  Four focused Settings sections: Tastes, Boldness, Area & Mobility, and Note.
//

import SwiftUI

struct TastesSection: View {
    @Bindable var model: SettingsScreenModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Eyebrow(text: "Tastes", color: Color("AppSecondaryText"), number: "01")

            ProfilePillField(
                label: "What draws you out",
                hint: "Pick a few favorites or add your own.",
                presets: ProfileVocabulary.interests,
                selected: model.interests,
                placeholder: "Add your own…",
                onToggle: { model.toggleInterest($0) },
                onAdd: { model.addCustomInterest($0) }
            )
        }
    }
}

struct BoldnessSection: View {
    @Bindable var model: SettingsScreenModel
    let currentState: BoldnessState

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Eyebrow(text: "Adventure Style", color: Color("AppSecondaryText"), number: "02")

            BoldnessDial(level: $model.boldnessBaseline)

            Text("Current adaptive level: \(currentState.roundedTier.displayName) (\(String(format: "%.1f", currentState.effective))/5.0). As you unlock spots, future sets naturally include bolder options alongside easy wins.")
                .font(.caption)
                .foregroundStyle(Color("AppSecondaryText"))
        }
    }
}

struct ExploreGroundSection: View {
    @Bindable var model: SettingsScreenModel
    let onPickArea: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow(text: "Area & Logistics", color: Color("AppSecondaryText"), number: "03")

            VStack(alignment: .leading, spacing: 8) {
                MicroLabel(text: "Default Explore Area")

                Button(action: onPickArea) {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(Color("AppPrimary"))
                        Text(model.selectedArea?.name ?? "Choose an area")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color("AppPrimaryText"))
                            .lineLimit(1)
                        Spacer()
                        Text("Change")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color("AppPrimary"))
                    }
                    .padding(14)
                    .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(PressableButtonStyle())
            }

            EnumPillField(
                label: "How you get around",
                selected: model.transportation,
                onToggle: { model.toggleTransportation($0) }
            )

            EnumPillField(
                label: "Typical spend",
                selected: model.budget,
                onToggle: { model.toggleBudget($0) }
            )
        }
    }
}

struct DetailsSection: View {
    @Bindable var model: SettingsScreenModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "Extra Note (Optional)", color: Color("AppSecondaryText"), number: "04")

            TextField(
                "Dietary notes, schedule quirks, anything that sharpens picks…",
                text: $model.additionalContext,
                axis: .vertical
            )
            .font(.body)
            .foregroundStyle(Color("AppPrimaryText"))
            .lineLimit(3...6)
            .padding(16)
            .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .characterLimit(ValidationLimits.additionalContextChars, $model.additionalContext)

            CharacterCounter(count: model.additionalContext.count, limit: ValidationLimits.additionalContextChars)
        }
    }
}
