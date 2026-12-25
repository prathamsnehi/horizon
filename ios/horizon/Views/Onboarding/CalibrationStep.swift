//
//  CalibrationStep.swift
//  horizon
//
//  Screen 3 — Adventure Pace (BoldnessDial) + Mobility + Budget.
//

import SwiftUI

struct CalibrationStep: View {
    @Bindable var model: OnboardingFlowScreenModel
    let onBack: () -> Void
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(width: 38, height: 38)
                        .background(Color("AppSurface"), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Back")

                OnboardingProgressBar(currentStep: 2)

                Color.clear.frame(width: 38, height: 38)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("How do you like to explore?")
                            .font(.title.weight(.bold))
                            .foregroundStyle(Color("AppPrimaryText"))
                        Text("Sets your starting pace — bolder options mix in naturally as you unlock places.")
                            .font(.subheadline)
                            .foregroundStyle(Color("AppSecondaryText"))
                    }

                    BoldnessDial(level: $model.boldnessBaseline)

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
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 28)
            }

            Button(action: onContinue) {
                HStack(spacing: 8) {
                    Text("Continue")
                    Image(systemName: "arrow.right")
                }
                .primaryCapsule(isEnabled: model.canFinishCalibration)
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(!model.canFinishCalibration)
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
    }
}
