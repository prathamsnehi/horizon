//
//  PrimaryCTA.swift
//  horizon
//
//  Flat solid primary CTA capsule with adaptive AppOnPrimary contrast.
//

import SwiftUI

extension View {
    /// Dresses a button's label as the primary CTA: `.headline` AppOnPrimary
    /// text on a solid AppPrimary capsule, dimmed when disabled.
    /// Pair with `.buttonStyle(PressableButtonStyle())` and `.disabled`.
    func primaryCapsule(isEnabled: Bool = true) -> some View {
        self
            .font(.headline)
            .foregroundStyle(Color("AppOnPrimary"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color("AppPrimary"), in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
    }
}
