import SwiftUI

struct MapScreen: View {
    let model: MapScreenModel
    let hasActiveQuest: Bool
    @Binding var selectedTab: MainTabView.AppTab
    let openQuest: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var mapRevision = 0

    private var mapAvailable: Bool { model.camera.failure == nil }

    private var showNoQuestNudge: Bool {
        mapAvailable && !hasActiveQuest && model.camera.perspective == .nearby && model.pendingReveal == nil
    }

    private var revealTaskID: String {
        "\(visible)-\(selectedTab)-\(model.pendingReveal?.id.rawValue ?? -1)"
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if mapAvailable {
                    SatelliteMap(
                        model: model,
                        reducedMotion: reducedMotion,
                        bottomInset: proxy.safeAreaInsets.bottom,
                        onOpenQuest: openQuest
                    )
                    .id(mapRevision)
                    .ignoresSafeArea()
                } else {
                    unavailable
                }

                VStack(spacing: 0) {
                    MapControls(model: model, mapAvailable: mapAvailable, openQuest: openQuest)
                        .padding(.horizontal, 20)
                    Spacer()
                    if showNoQuestNudge {
                        noQuestNudge
                            .padding(.bottom, 34)
                            .transition(.opacity)
                    }
                }
                .padding(.top, 8)
                .animation(reducedMotion ? nil : .snappy(duration: 0.25), value: showNoQuestNudge)
            }
        }
        .background { AmbientBackground() }
        .foregroundStyle(Color("AppPrimaryText"))
        .onAppear { visible = true }
        .onChange(of: visible && selectedTab == .map && scenePhase == .active && !reducedMotion) { _, active in
            model.camera.animateFog = active
            if !active && model.pendingReveal == nil { model.finishAnimations() }
        }
        .onDisappear {
            visible = false
            model.camera.animateFog = false
            if model.pendingReveal == nil { model.finishAnimations() }
        }
        .task(id: revealTaskID) {
            guard visible, selectedTab == .map, let quest = model.pendingReveal else { return }
            model.frameForReveal(quest, reducedMotion: reducedMotion)
            if !reducedMotion {
                try? await Task.sleep(for: .milliseconds(380))
                guard !Task.isCancelled else { return }
            }
            model.reveal(quest, animated: !reducedMotion)
        }
    }

    private var noQuestNudge: some View {
        Button {
            selectedTab = .explore
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("AppPrimary"))
                Text("Pick a quest in Explore")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("AppPrimaryText"))
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color("AppSecondaryText"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Capsule())
        }
        .liquidGlass(in: Capsule())
        .buttonStyle(PressableButtonStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Pick a quest in Explore")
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
