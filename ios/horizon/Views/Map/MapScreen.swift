import SwiftUI

struct MapScreen: View {
    let model: MapScreenModel
    @Binding var selectedTab: MainTabView.AppTab
    let openQuest: () -> Void
    let chooseCity: (MapCity) -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var headingHeight: CGFloat = 46
    @State private var mapRevision = 0
    @State private var sheetHeight: CGFloat = 142

    private var mapAvailable: Bool { model.camera.failure == nil }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if mapAvailable {
                    SatelliteMap(model: model, reducedMotion: reducedMotion,
                                 bottomInset: proxy.safeAreaInsets.bottom + sheetHeight)
                        .animation(motion, value: sheetHeight)
                        .id(mapRevision)
                        .ignoresSafeArea()
                } else {
                    unavailable
                }
                VStack(spacing: 0) {
                    MapControls(model: model, mapAvailable: mapAvailable, openQuest: openQuest)
                        .padding(.horizontal, 20)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headingHeight = $0 }
                    Spacer(minLength: 10)
                    VStack(spacing: 0) {
                        if mapAvailable {
                            MapQuestSheet(model: model, height: proxy.size.height - headingHeight - 100,
                                          complete: complete, chooseCity: chooseCity)
                                .disabled(model.pendingReveal != nil)
                            Divider().padding(.horizontal, 20)
                        }
                        tabs
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheetHeight = $0 }
                    .background {
                        UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30)
                            .fill(Color("AppSurface"))
                            .ignoresSafeArea(edges: .bottom)
                            .shadow(color: .black.opacity(0.14), radius: 18, y: -4)
                    }
                    .animation(motion, value: model.selected)
                    .animation(motion, value: model.expanded)
                }
                .padding(.top, 8)
            }
        }
        .background { AmbientBackground() }
        .foregroundStyle(Color("AppPrimaryText"))
        .onAppear { visible = true }
        .onChange(of: visible && selectedTab == .map && scenePhase == .active && !reducedMotion) { _, active in
            model.camera.animateFog = active
            if !active { model.finishAnimations() }
        }
        .onDisappear {
            visible = false
            model.camera.animateFog = false
            model.finishAnimations()
        }
    }

    private var motion: Animation? { reducedMotion ? nil : .snappy(duration: 0.34) }

    private func complete(_ quest: MapQuest) {
        withAnimation(motion, completionCriteria: .removed) {
            model.complete(quest)
        } completion: {
            model.reveal(quest, animated: !reducedMotion)
        }
    }

    // Only the map root folds navigation into the sheet. The other screens
    // keep the system tab bar and the same TabView selection.
    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(MainTabView.AppTab.allCases, id: \.self) { tab in
                let selected = tab == selectedTab
                Button {
                    if tab == .map {
                        model.navigate(.nearby, reducedMotion: reducedMotion)
                    } else {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.title3)
                            .frame(height: 24)
                        Text(tab.rawValue)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(selected ? Color("AppPrimaryText") : Color("AppSecondaryText"))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background {
                        if selected {
                            Capsule().fill(Color("AppPrimary").opacity(0.25))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }

    private var unavailable: some View {
        ContentUnavailableView {
            Label("Map unavailable", systemImage: "map")
        } description: {
            Text(model.camera.failure ?? "Check your connection and try again.")
        } actions: {
            Button("Retry") {
                model.camera.failure = nil
                mapRevision += 1
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
