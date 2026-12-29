import SwiftUI

struct ExploreAreaStep: View {
    let model: OnboardingFlowScreenModel
    let onStartExploring: () -> Void

    var body: some View {
        AreaSearchList { area in
            model.selectedArea = area
            onStartExploring()
        }
        .navigationTitle("Where would you like to explore?")
    }
}
