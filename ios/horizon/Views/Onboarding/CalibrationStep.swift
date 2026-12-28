import SwiftUI

struct CalibrationStep: View {
    @Bindable var model: OnboardingFlowScreenModel
    let onContinue: () -> Void

    var body: some View {
        Form {
            Section {
                PacePicker(level: $model.boldnessBaseline)
            }
            PreferenceSection(label: "How you get around", selected: model.transportation,
                              onToggle: model.toggleTransportation)
            PreferenceSection(label: "Typical spend", selected: model.budget,
                              onToggle: model.toggleBudget)
        }
        .navigationTitle("Your outings")
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                if !model.canFinishCalibration {
                    Text(model.transportation.isEmpty ? "Choose how you get around." : "Choose what you like to spend.")
                        .font(.footnote)
                        .padding(.top, 8)
                }
                ContinueButton(action: onContinue).disabled(!model.canFinishCalibration)
            }
            .background(.bar)
        }
    }
}
