//
//  ExploreScreen.swift
//  horizon
//
//  Tab 2 — the swipe deck. Left = not now (never destructive), right =
//  commit. Owns state and actions; the machinery is in DeckStack.swift.
//

import SwiftUI
import SwiftData

struct ExploreScreen: View {
    let mapSession: MapSession
    let onQuestActivated: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Query private var quests: [Quest]
    @Query private var profiles: [UserProfile]

    @State private var deckIndex = 0
    @State private var dragOffset: CGSize = .zero
    @State private var crossedThreshold = false
    @State private var pendingCommit: MapQuestOffer?
    @State private var showSettingsSheet = false
    // Set when Settings confirms "Delete all data"; the wipe runs from the
    // sheet's onDismiss so the deleted profile isn't referenced mid-teardown.
    @State private var pendingReset = false

    private let swipeThreshold: CGFloat = 120

    private var flyOutDistance: CGFloat { UIScreen.main.bounds.width * 1.5 }

    // MARK: Deck contents

    private var currentModel: MapScreenModel { mapSession.current }
    private var currentCity: MapCity { currentModel.city }
    private var availableQuests: [MapQuestOffer] { currentModel.availableQuests }

    private var activeSwiftDataQuest: Quest? {
        quests.first { $0.status == .active }
    }

    private var deck: [DeckEntry] {
        [.base] + availableQuests.enumerated().map { .quest($1, position: $0 + 1) }
    }

    /// -1…1, left…right.
    private var dragProgress: CGFloat {
        max(-1, min(1, dragOffset.width / swipeThreshold))
    }

    // MARK: Body

    var body: some View {
        let entries = deck
        let isBaseCard = deckIndex % entries.count == 0
        ZStack {
            AmbientBackground()

            // Warms with the brand color on a right-drag over a quest card.
            DirectionTint(strength: isBaseCard ? 0 : Double(max(0, dragProgress)) * 0.08)

            VStack(spacing: 12) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .zIndex(1)

                DeckStack(
                    deckIndex: deckIndex,
                    deck: entries,
                    dragProgress: dragProgress,
                    dragOffset: dragOffset,
                    gesture: dragGesture,
                    city: currentCity,
                    activeQuest: currentModel.activeQuest,
                    hasCompletedAny: !currentModel.completed.isEmpty,
                    actions: DeckActions(
                        onBrowse: swipeLeft,
                        onViewActive: onQuestActivated,
                        onResetCity: resetCurrentCity,
                        onPass: swipeLeft,
                        onCommit: swipeRight
                    )
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }

            if let offer = pendingCommit {
                CommitConfirmCard(
                    questTitle: offer.quest.title,
                    hasActiveQuest: activeSwiftDataQuest != nil,
                    onCommit: { commit(offer) },
                    onCancel: cancelCommit
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: pendingCommit != nil)
        .sensoryFeedback(.selection, trigger: crossedThreshold)
        .onChange(of: currentCity.id) {
            resetDeckPosition()
        }
        .onChange(of: entries.count == 1) { _, isEmpty in
            if isEmpty {
                resetDeckPosition()
            }
        }
        .sheet(isPresented: $showSettingsSheet, onDismiss: {
            // The sheet is fully gone now, so wiping (which flips
            // hasCompletedOnboarding and swaps the root to onboarding)
            // has no live view holding the deleted profile.
            if pendingReset {
                pendingReset = false
                LocalDataReset.wipe(context: modelContext)
            }
        }) {
            if let profile = profiles.first {
                SettingsScreen(profile: profile, onRequestReset: { pendingReset = true })
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            Menu {
                ForEach(MapCity.all) { city in
                    Button {
                        mapSession.choose(city)
                    } label: {
                        if city.id == currentCity.id {
                            Label(cityMenuLabel(for: city), systemImage: "checkmark")
                        } else {
                            Text(cityMenuLabel(for: city))
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(Color("AppPrimary"))
                    Text(currentCity.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color("AppSecondaryText"))
                }
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Color("AppSurface"), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(Color("AppSecondaryText").opacity(0.18), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
                .contentShape(Capsule())
            }
            .menuOrder(.fixed)
            .accessibilityLabel("City: \(currentCity.name)")
            .accessibilityHint("Switch city")

            Spacer()

            if profiles.first != nil {
                Button {
                    showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(width: 40, height: 40)
                        .contentShape(Circle())
                }
                .liquidGlass(in: Circle())
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Settings")
            }
        }
    }

    private func cityMenuLabel(for city: MapCity) -> String {
        city.country == city.name ? city.name : "\(city.name), \(city.country)"
    }

    private func resetDeckPosition() {
        pendingCommit = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            deckIndex = 0
            dragOffset = .zero
        }
    }

    private func resetCurrentCity() {
        for oldActive in quests where oldActive.status == .active {
            if let mapQuestID = oldActive.mapQuestID,
               MapCity.find(mapQuestID: mapQuestID)?.city.id == currentCity.id {
                modelContext.delete(oldActive)
            }
        }
        currentModel.reset(reducedMotion: reducedMotion)
        resetDeckPosition()
    }

    // MARK: Gesture

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard pendingCommit == nil, !availableQuests.isEmpty else { return }
                dragOffset = value.translation
                crossedThreshold = abs(value.translation.width) > swipeThreshold
            }
            .onEnded { value in
                crossedThreshold = false
                guard pendingCommit == nil, !availableQuests.isEmpty else { return }
                let projected = value.predictedEndTranslation.width

                if value.translation.width > swipeThreshold || projected > swipeThreshold * 2.5 {
                    swipeRight()
                } else if value.translation.width < -1 * swipeThreshold || projected < -1 * swipeThreshold * 2.5 {
                    swipeLeft()
                } else {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    // MARK: Swipe actions

    private func swipeLeft() {
        guard !availableQuests.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        flyOutAndAdvance(toX: -1 * flyOutDistance)
    }

    private func swipeRight() {
        let entries = deck
        guard entries.count > 1 else { return }
        switch entries[deckIndex % entries.count] {
        case .base:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            flyOutAndAdvance(toX: flyOutDistance)
        case .quest(let offer, _):
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                dragOffset = CGSize(width: 340, height: dragOffset.height * 0.4)
            }
            pendingCommit = offer
        }
    }

    private func flyOutAndAdvance(toX x: CGFloat) {
        let cityID = currentCity.id
        let expectedCount = availableQuests.count
        withAnimation(.easeOut(duration: 0.3)) {
            dragOffset = CGSize(width: x, height: dragOffset.height)
        }
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if currentCity.id == cityID && availableQuests.count == expectedCount {
                    deckIndex += 1
                }
                dragOffset = .zero
            }
        }
    }

    private func cancelCommit() {
        pendingCommit = nil
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            dragOffset = .zero
        }
    }

    private func commit(_ offer: MapQuestOffer) {
        for oldActive in quests where oldActive.status == .active {
            if oldActive.mapQuestID != nil {
                modelContext.delete(oldActive)
            } else {
                oldActive.returnToDeck()
            }
        }

        let quest = offer.makeQuest(in: currentCity)
        quest.activate(replacing: nil)
        modelContext.insert(quest)
        mapSession.activate(offer.quest)

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        resetDeckPosition()
        onQuestActivated()
    }
}

#Preview {
    ExploreScreen(mapSession: MapSession(), onQuestActivated: {})
        .modelContainer(PreviewSwiftData.container)
}
