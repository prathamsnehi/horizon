//
//  ProfileFormControls.swift
//  horizon
//
//  Shared adventure-forward preference controls used in Onboarding and Settings:
//  the 1–5 Starting Boldness picker + preset display names for Budget & Mobility.
//

import SwiftUI

struct PacePicker: View {
    @Binding var level: Int

    private static let captions = [
        1: "Easygoing & scenic",
        2: "Chill with a spark",
        3: "Spontaneous explorer",
        4: "Ready for detours",
        5: "Daring — surprise me"
    ]

    private static let details = [
        1: "Great cafes, viewpoints, parks, and iconic spots at your own pace.",
        2: "Mostly relaxed local finds with an occasional playful twist.",
        3: "Off-the-beaten-path neighborhoods, new flavors, and hidden gems.",
        4: "Lively spots, bold local dares, and unfamiliar corners of town.",
        5: "High-energy adventures and wider fog unlocks. Chill spots always stay available."
    ]

    var body: some View {
        Picker("Pace", selection: $level) {
            ForEach(1...5, id: \.self) { value in
                Text(Self.captions[value] ?? "").tag(value)
            }
        }
        Text(Self.details[level] ?? "")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

struct PreferenceSection<Option: ProfileOption>: View {
    let label: String
    let selected: [Option]
    let onToggle: (Option) -> Void

    var body: some View {
        Section(label) {
            ForEach(Array(Option.allCases), id: \.self) { option in
                Toggle(option.displayName, isOn: Binding(
                    get: { selected.contains(option) },
                    set: { _ in onToggle(option) }
                ))
                .tint(Color("AppPrimary"))
            }
        }
    }
}

extension BudgetLevel: ProfileOption {
    var displayName: String {
        switch self {
        case .free: "Free"
        case .cheap: "Casual $"
        case .moderate: "Moderate $$"
        case .splurge: "Splurge $$$"
        }
    }
}

extension TransportationMode: ProfileOption {
    var displayName: String {
        switch self {
        case .walking: "Walking"
        case .bike: "Bike"
        case .publicTransport: "Transit"
        case .car: "Car"
        case .rideshare: "Rideshare"
        }
    }
}

struct InterestOptions: View {
    let selected: [String]
    let onToggle: (String) -> Void

    var body: some View {
        let options = ProfileVocabulary.interestOptions(presets: ProfileVocabulary.interests, selected: selected)
        ForEach(options, id: \.self) { option in
            Toggle(isOn: Binding(
                get: { selected.contains(option) },
                set: { _ in onToggle(option) }
            )) {
                Label(option, systemImage: TasteCard.presets.first { $0.label == option }?.icon ?? "star")
            }
            .tint(Color("AppPrimary"))
        }
    }
}
