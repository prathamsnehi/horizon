import SwiftUI

struct TasteDeckStep: View {
    let model: OnboardingFlowScreenModel
    let onContinue: () -> Void

    var body: some View {
        Form {
            Section {
                Text("Pick what you like, or leave it to us. You can change this in Settings.")
            }
            Section {
                InterestOptions(selected: model.interests, onToggle: model.toggleInterest)
            }
        }
        .navigationTitle("Your interests")
        .safeAreaInset(edge: .bottom) { ContinueButton(action: onContinue) }
    }
}
