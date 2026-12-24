//
//  ProfileFormControls.swift
//  horizon
//
//  Shared adventure-forward preference controls used in Onboarding and Settings:
//  the 1–5 Starting Boldness dial + preset display names for Budget & Mobility.
//

import SwiftUI

struct BoldnessDial: View {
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
        VStack(alignment: .leading, spacing: 10) {
            Slider(
                value: Binding(
                    get: { Double(level) },
                    set: { level = Int($0.rounded()) }
                ),
                in: 1...5,
                step: 1
            )
            .tint(Color("AppPrimary"))
            .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: level)

            HStack {
                Text("Chill")
                Spacer()
                Text("Spontaneous")
                Spacer()
                Text("Adventurous")
            }
            .font(.caption2)
            .fontWeight(.medium)
            .foregroundStyle(Color("AppSecondaryText"))

            VStack(alignment: .leading, spacing: 4) {
                Text(Self.captions[level] ?? "")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color("AppPrimary"))

                Text(Self.details[level] ?? "")
                    .font(.footnote)
                    .foregroundStyle(Color("AppSecondaryText"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentTransition(.opacity)
            .animation(.easeInOut(duration: 0.15), value: level)
        }
    }
}

extension BudgetLevel: PillDisplayable {
    var displayName: String {
        switch self {
        case .free: "Free"
        case .cheap: "Casual $"
        case .moderate: "Moderate $$"
        case .splurge: "Splurge $$$"
        }
    }
}

extension TransportationMode: PillDisplayable {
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
