//
//  DifficultyPips.swift
//  horizon
//
//  Three intensity pips representing Chill · Spontaneous · Adventurous.
//

import SwiftUI

struct BoldnessPips: View {
    let tier: BoldnessTier

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: "circle.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(
                        index < tier.pipCount
                            ? tier.displayColor
                            : Color("AppSecondaryText").opacity(0.28)
                    )
            }
        }
        .accessibilityHidden(true)
    }
}
