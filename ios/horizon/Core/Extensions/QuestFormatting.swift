//
//  QuestFormatting.swift
//  horizon
//
//  Locale-aware display formatting shared across Sidequest cards, floating map
//  cards, and Logbook.
//

import Foundation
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
        distanceMiles.map { Self.formatDistance($0) }
    }

    static func formatDistance(_ miles: Double, locale: Locale = .current) -> String {
        if locale.measurementSystem == .metric {
            let meters = miles * 1_609.344
            if meters < 100 { return "< 100 m" }
            if meters < 1_000 {
                let rounded = Int((meters / 10).rounded()) * 10
                return "\(rounded) m"
            }
            return String(format: "%.1f km", meters / 1_000)
        }
        return miles < 0.1 ? "< 0.1 mi" : String(format: "%.1f mi", miles)
    }

    var formattedUnlockRadius: String {
        Self.formatUnlockRadius(unlockRadiusMeters)
    }

    static func formatUnlockRadius(_ meters: Double, locale: Locale = .current) -> String {
        if locale.measurementSystem == .metric {
            if meters >= 1_000 {
                return String(format: "%.1f km radius", meters / 1_000)
            }
            let rounded = Int((meters / 10).rounded()) * 10
            return "\(max(100, rounded)) m radius"
        }
        let feet = meters * 3.28084
        if feet < 1_000 {
            let rounded = Int((feet / 50).rounded()) * 50
            return "\(max(350, rounded)) ft radius"
        }
        return String(format: "%.1f mi radius", max(0.2, meters / 1_609.344))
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

    /// Defensive localization for cached or incoming Live Drop weather reasons
    /// so stray °C/°F tokens match the user's locale automatically.
    var formattedLiveReason: String? {
        guard let raw = liveReason?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        return Self.localizeLiveReason(raw)
    }

    static func localizeLiveReason(_ raw: String, locale: Locale = .current) -> String {
        let wantsFahrenheit = locale.measurementSystem == .us
        var result = raw

        // 1. Collapse dual parenthetical pairs like "15°C (59°F)" -> keep the locale unit.
        if let dualRegex = try? NSRegularExpression(
            pattern: #"(-?\d+(?:\.\d+)?)\s*°\s*([CF])\s*\(\s*(-?\d+(?:\.\d+)?)\s*°\s*([CF])\s*\)"#,
            options: [.caseInsensitive]
        ) {
            let ns = result as NSString
            let matches = dualRegex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                let u1 = ns.substring(with: match.range(at: 2)).uppercased()
                let v1 = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let v2 = Double(ns.substring(with: match.range(at: 3))) ?? 0
                let u2 = ns.substring(with: match.range(at: 4)).uppercased()
                let chosen: String
                if wantsFahrenheit {
                    let f = u1 == "F" ? v1 : (u2 == "F" ? v2 : v1 * 9 / 5 + 32)
                    chosen = "\(Int(f.rounded()))°F"
                } else {
                    let c = u1 == "C" ? v1 : (u2 == "C" ? v2 : (v1 - 32) * 5 / 9)
                    chosen = "\(Int(c.rounded()))°C"
                }
                result = (result as NSString).replacingCharacters(in: match.range, with: chosen)
            }
        }

        // 2. Convert any remaining single "-7°C" / "19°F" token to the user's locale.
        if let singleRegex = try? NSRegularExpression(
            pattern: #"(-?\d+(?:\.\d+)?)\s*°\s*([CF])"#,
            options: [.caseInsensitive]
        ) {
            let ns = result as NSString
            let matches = singleRegex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                let value = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let unit = ns.substring(with: match.range(at: 2)).uppercased()
                let replacement: String
                if wantsFahrenheit && unit == "C" {
                    replacement = "\(Int((value * 9 / 5 + 32).rounded()))°F"
                } else if !wantsFahrenheit && unit == "F" {
                    replacement = "\(Int(((value - 32) * 5 / 9).rounded()))°C"
                } else {
                    replacement = "\(Int(value.rounded()))°\(unit)"
                }
                result = (result as NSString).replacingCharacters(in: match.range, with: replacement)
            }
        }

        return result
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

    /// Restrained monochromatic + signature accent hierarchy (zero rainbow clutter).
    var displayColor: Color {
        switch self {
        case .chill: Color("AppSecondaryText")
        case .spontaneous: Color("AppPrimaryText")
        case .adventurous: Color("AppPrimary")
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
