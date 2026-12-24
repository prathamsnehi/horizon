//
//  DeckStack.swift
//  horizon
//
//  Explore's swipe-deck machinery: DeckEntry, DeckStack, DeckCardContent,
//  DeckCardFrame (depth + top-card drag), and DirectionTint.
//

import SwiftUI

/// One slot in the looping deck cycle: [base card, quest 1 … quest N].
enum DeckEntry {
    case base
    case quest(MapQuest, position: Int)
}

/// What cards can ask the screen to do. onPass/onCommit are here because
/// the card's own ✕/♥ buttons need them — the swipe gestures alone are
/// handled by the screen and wouldn't have to be passed down.
struct DeckActions {
    let onBrowse: () -> Void
    let onViewActive: () -> Void
    let onResetCity: () -> Void
    let onPass: () -> Void
    let onCommit: () -> Void
}

/// A stack that renders up to 3 cards at a time within ExploreScreen
/// (or just the sole base card when no swipeable quests remain).
struct DeckStack<SwipeGesture: Gesture>: View {
    let deckIndex: Int
    let deck: [DeckEntry]
    /// -1…1, left…right.
    let dragProgress: CGFloat
    let dragOffset: CGSize
    let gesture: SwipeGesture
    let city: MapCity
    let activeQuest: MapQuest?
    let hasCompletedAny: Bool
    let actions: DeckActions

    private var visibleIndices: [Int] {
        deck.count > 1 ? [deckIndex + 2, deckIndex + 1, deckIndex] : [deckIndex]
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                ForEach(visibleIndices, id: \.self) { absoluteIndex in
                    DeckCardFrame(
                        depth: absoluteIndex - deckIndex,
                        isSwipeable: deck.count > 1,
                        dragProgress: dragProgress,
                        dragOffset: dragOffset,
                        size: CGSize(width: geo.size.width, height: geo.size.height - 12),
                        gesture: gesture,
                        content: DeckCardContent(
                            entry: deck[absoluteIndex % deck.count],
                            isStartOfDeck: absoluteIndex == 0,
                            totalQuests: deck.count - 1,
                            city: city,
                            activeQuest: activeQuest,
                            hasCompletedAny: hasCompletedAny,
                            actions: actions
                        )
                    )
                }
            }
        }
    }
}

/// A card's place-in-stack presentation: scaled and offset by depth,
/// the next card lifting toward full size as the top card drags, and
/// the drag transforms + swipe gesture applied to the top card only.
struct DeckCardFrame<SwipeGesture: Gesture>: View {
    let depth: Int
    let isSwipeable: Bool
    /// -1…1, left…right.
    let dragProgress: CGFloat
    let dragOffset: CGSize
    let size: CGSize
    let gesture: SwipeGesture
    let content: DeckCardContent

    var body: some View {
        let lift = depth == 1 ? min(1, abs(dragProgress)) : 0
        let isTopCard = depth == 0
        let shadowStrength = Double(isTopCard ? 1 : lift)

        content
            .frame(width: size.width, height: size.height)
            .background(
                RoundedRectangle(cornerRadius: 32)
                    .fill(Color("AppSurface"))
                    .shadow(color: .black.opacity(0.07 * shadowStrength), radius: 4, y: 3)
                    .shadow(color: .black.opacity(0.16 * shadowStrength), radius: 22, y: 14)
            )
            .scaleEffect(isTopCard ? 1 : 1 - 0.06 * CGFloat(depth) + 0.06 * lift)
            .offset(y: isTopCard ? 0 : CGFloat(depth) * 14 - lift * 14)
            .opacity(depth == 2 ? 0.5 : 1)
            .offset(isTopCard ? dragOffset : .zero)
            .rotationEffect(
                .degrees(isTopCard ? Double(dragOffset.width / 18) : 0),
                anchor: .bottom
            )
            // .subviews keeps the card's own buttons alive while ignoring
            // the swipe gesture on background cards or a single-card deck.
            .gesture(gesture, including: isTopCard && isSwipeable ? .all : .subviews)
    }
}

/// What a deck slot renders: the base card, or one quest card.
struct DeckCardContent: View {
    let entry: DeckEntry
    let isStartOfDeck: Bool
    let totalQuests: Int
    let city: MapCity
    let activeQuest: MapQuest?
    let hasCompletedAny: Bool
    let actions: DeckActions

    var body: some View {
        switch entry {
        case .base:
            BaseCard(
                form: isStartOfDeck ? .start : .end,
                city: city,
                hasQuests: totalQuests > 0,
                activeQuest: activeQuest,
                hasCompletedAny: hasCompletedAny,
                onBrowse: actions.onBrowse,
                onViewActive: actions.onViewActive,
                onResetCity: actions.onResetCity
            )
        case .quest(let quest, let position):
            SwipeQuestCard(
                quest: quest,
                city: city,
                position: position,
                total: totalQuests,
                onPass: actions.onPass,
                onCommit: actions.onCommit
            )
        }
    }
}

/// Tints the background with AppPrimary during a right-drag over a quest card.
struct DirectionTint: View {
    let strength: Double

    var body: some View {
        Color("AppPrimary")
            .opacity(strength)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}
