//
//  QuestFormatting.swift
//  horizon
//
//  Display formatting shared across Sidequest cards, bottom sheets, and Logbook.
//

import SwiftUI

extension Quest {
    var formattedActivityTime: String {
        Self.formatActivityMinutes(estimatedActivityMinutes)
    }

    static func formatActivityMinutes(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours) hr" : "\(hours) hr \(remainder) min"
    }

    var formattedDistance: String? {
        distanceMiles.map(Self.formatMiles)
    }

    static func formatMiles(_ miles: Double) -> String {
        miles < 0.1 ? "< 0.1 mi" : String(format: "%.1f mi", miles)
    }

    var formattedUnlockRadius: String {
        Self.formatUnlockRadius(unlockRadiusMeters)
    }

    static func formatUnlockRadius(_ meters: Double) -> String {
        if meters >= 1_000 {
            return String(format: "%.1f km unlock", meters / 1_000)
        }
        let rounded = Int((meters / 10).rounded()) * 10
        return "\(max(100, rounded)) m unlock"
    }

    var placeLine: String {
        if let distance = formattedDistance {
            return "\(placeDisplayName) · \(distance)"
        }
        return placeDisplayName
    }

    var completedDateLabel: String? {
        completedAt?.formatted(.dateTime.month(.abbreviated).day().year())
    }

    var liveCountdownText: String? {
        guard let expiresAt, isLiveDrop else { return nil }
        let remaining = expiresAt.timeIntervalSinceNow
        guard remaining > 0 else { return "Ended" }
        let totalMinutes = Int(remaining / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours >= 1 {
            return "\(hours)h \(minutes)m left"
        }
        return "\(max(1, minutes))m left"
    }
}

extension BoldnessTier {
    var displayName: String {
        switch self {
        case .chill: "Chill"
        case .spontaneous: "Spontaneous"
        case .adventurous: "Adventurous"
        }
    }

    var displayColor: Color {
        switch self {
        case .chill: Color.teal
        case .spontaneous: Color("AppPrimary")
        case .adventurous: Color.orange
        }
    }

    var pipCount: Int {
        switch self {
        case .chill: 1
        case .spontaneous: 2
        case .adventurous: 3
        }
    }
}

extension DiscoveryKind {
    var badgeText: String {
        switch self {
        case .iconic: "MUST-SEE"
        case .personal: "FOR YOU"
        case .liveDrop: "LIVE DROP"
        }
    }
}

extension PerceivedBoldness {
    var displayName: String {
        switch self {
        case .easygoing: "Easygoing"
        case .justRight: "Just right"
        case .bold: "Bold"
        }
    }
}

extension TransportationMode {
    var systemIconName: String {
        switch self {
        case .walking: "figure.walk"
        case .bike: "bicycle"
        case .publicTransport: "bus.fill"
        case .car: "car.fill"
        case .rideshare: "car.front.waves.up"
        }
    }
}
