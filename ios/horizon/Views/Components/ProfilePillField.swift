//
//  ProfilePillField.swift
//  horizon
//
//  The two labelled pill fields the profile is built from — free-form lists
//  and preset-only enums — using crisp native Dynamic Type labels.
//

import SwiftUI

struct ProfilePillField: View {
    var label: String? = nil
    var hint: String? = nil
    let presets: [String]
    let selected: [String]
    let placeholder: String
    let onToggle: (String) -> Void
    let onAdd: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                    if let hint {
                        Text(hint)
                            .font(.footnote)
                            .foregroundStyle(Color("AppSecondaryText"))
                    }
                }
            }

            SelectablePillGrid(
                options: ProfileVocabulary.pillOptions(presets: presets, selected: selected),
                isSelected: { selected.contains($0) },
                onToggle: onToggle
            )

            CustomPillInput(placeholder: placeholder, onAdd: onAdd)
        }
    }
}

struct EnumPillField<Value: PillDisplayable>: View {
    let label: String
    let selected: [Value]
    let onToggle: (Value) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("AppPrimaryText"))

            FlowLayout(spacing: 10) {
                ForEach(Array(Value.allCases), id: \.self) { value in
                    SelectablePill(
                        label: value.displayName,
                        isSelected: selected.contains(value),
                        onTap: { onToggle(value) }
                    )
                }
            }
        }
    }
}
