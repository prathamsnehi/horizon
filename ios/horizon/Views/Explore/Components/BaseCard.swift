//
//  BaseCard.swift
//  horizon
//
//  End-of-deck / empty / retry bookend card for an Explore area.
//

import SwiftUI

struct BaseCard: View {
    let areaName: String
    let activePinCount: Int
    let emptyMessage: String?
    let errorMessage: String?
    let onRefresh: () -> Void
    let onViewMap: () -> Void
    let onSwitchArea: (() -> Void)?

    private var shortArea: String {
        AreaLabelFormatter.shortDisplayName(areaName)
    }

    var body: some View {
        ContentUnavailableView {
            Label(headline, systemImage: errorMessage == nil ? "safari" : "exclamationmark.circle")
        } description: {
            Text(subtitle)
        } actions: {
            Button(errorMessage == nil ? "Find More Sidequests" : "Try Again", action: onRefresh)
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color("AppOnPrimary"))
            if activePinCount > 0 {
                Button("View Pinned Sidequests", action: onViewMap)
                    .tint(.primary)
            }
            if let onSwitchArea {
                Button("Change Area", action: onSwitchArea)
                    .tint(.primary)
            }
        }
    }

    private var headline: String {
        if errorMessage != nil { return "Couldn't load Sidequests." }
        if emptyMessage != nil { return "Nothing new right here." }
        return activePinCount > 0 ? "You're set to explore." : "You've seen this set."
    }

    private var subtitle: String {
        if let errorMessage { return errorMessage }
        if let emptyMessage { return emptyMessage }
        if activePinCount > 0 {
            return "Head to the Map to unlock your pinned stops, or find a fresh batch around \(shortArea)."
        }
        return "See what else is around \(shortArea)."
    }
}
