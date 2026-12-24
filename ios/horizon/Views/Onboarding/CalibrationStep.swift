//
//  CalibrationStep.swift
//  horizon
//
//  Screen 3 — Adventure Intensity (BoldnessDial) + Mobility + Budget.
//  Zero clinical self-help framing; focused solely on signals that directly
//  shape MapKit search radii and Sidequest curation.
//

import SwiftUI

struct CalibrationStep: View {
    @Bindable var model: OnboardingFlowScreenModel
    let onBack: () -> Void
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(width: 38, height: 38)
                        .background(Color("AppSurface"), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Back")

                Spacer()

                MicroLabel(text: "STEP 3 OF 4")
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow(text: "CALIBRATE", color: Color("AppPrimary"))
                        Text("How do you like to explore?")
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(Color("AppPrimaryText"))
                        Text("This sets your starting pace — as you unlock spots, future sets naturally mix in bolder options too.")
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
