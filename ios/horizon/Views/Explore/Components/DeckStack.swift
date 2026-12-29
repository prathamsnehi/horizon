//
//  DeckStack.swift
//  horizon
//
//  Stable-UUID swipe-deck machinery for Explore & Map "Explore this area".
//  Only the top card accepts hits and exposes accessibility elements.
//  Renders a calm, full-bleed loading card inside the same card frame while
//  curating fresh Sidequests.
//

import MapKit
import SwiftUI

enum DeckSlot: Identifiable {
    case curating
    case quest(Quest, position: Int)
    case bookend

    var id: String {
        switch self {
        case .curating: return "slot-curating"
        case .quest(let q, _): return "slot-\(q.id.uuidString)"
        case .bookend: return "slot-bookend"
        }
    }
}

struct DeckActions {
    let onPass: (Quest) -> Void
    let onPin: (Quest) -> Void
    let onGo: (Quest) -> Void
    let onOpenPlaceInfo: (Quest) -> Void
    let onOpenLookAround: (MKLookAroundScene) -> Void
    let activePick: QuickPick?
    let onSearch: (QuickPick?) -> Void
    let onViewMap: () -> Void
    let onSwitchArea: (() -> Void)?
}

struct DeckStack<SwipeGesture: Gesture>: View {
    let slots: [DeckSlot]
    let totalCount: Int
    let areaName: String
    let nearbyOrigin: CLLocationCoordinate2D?
    let activePinCount: Int
    let emptyMessage: String?
    let errorMessage: String?
    /// -1...1, left...right.
    let dragProgress: CGFloat
    let dragOffset: CGSize
    let gesture: SwipeGesture
    let actions: DeckActions

    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    private var visibleSlots: [(depth: Int, slot: DeckSlot)] {
        let count = min(3, slots.count)
        guard count > 0 else { return [] }
        return (0..<count).reversed().map { depth in
            (depth, slots[depth])
        }
    }

    private var topIsSwipeable: Bool {
        if case .quest = slots.first { return true }
        return false
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                ForEach(visibleSlots, id: \.slot.id) { item in
                    let isTop = item.depth == 0
                    let lift = item.depth == 1 ? min(1, abs(dragProgress)) : 0
                    let shadowStrength = Double(isTop ? 1 : lift)

                    slotView(for: item.slot)
                        .allowsHitTesting(isTop)
                        .accessibilityHidden(!isTop)
                        .frame(width: geo.size.width, height: max(200, geo.size.height - 12))
                        .background(
                            RoundedRectangle(cornerRadius: 32, style: .continuous)
                                .fill(Color("AppSurface"))
                                .shadow(color: .black.opacity(0.06 * shadowStrength), radius: 4, y: 3)
                                .shadow(color: .black.opacity(0.14 * shadowStrength), radius: 20, y: 12)
                        )
                        .scaleEffect(isTop ? 1 : 1 - 0.055 * CGFloat(item.depth) + 0.055 * lift)
                        .offset(y: isTop ? 0 : CGFloat(item.depth) * 14 - lift * 14)
                        .opacity(item.depth == 2 ? 0.55 : 1)
                        .offset(isTop ? dragOffset : .zero)
                        .rotationEffect(
                            .degrees(isTop && !reducedMotion ? Double(dragOffset.width / 20) : 0),
                            anchor: .bottom
                        )
                        .gesture(gesture, including: isTop && topIsSwipeable ? .all : .subviews)
                }
            }
        }
    }

    @ViewBuilder
    private func slotView(for slot: DeckSlot) -> some View {
        switch slot {
        case .curating:
            ProgressView("Finding Sidequests in \(AreaLabelFormatter.shortDisplayName(areaName))…")
                .multilineTextAlignment(.center)
                .padding()

        case .quest(let quest, let position):
            SwipeQuestCard(
                quest: quest,
                nearbyOrigin: nearbyOrigin,
                position: position,
                total: max(totalCount, position),
                onPass: { actions.onPass(quest) },
                onPin: { actions.onPin(quest) },
                onGo: { actions.onGo(quest) },
                onOpenPlaceInfo: { actions.onOpenPlaceInfo(quest) },
                onOpenLookAround: actions.onOpenLookAround
            )

        case .bookend:
            BaseCard(
                areaName: areaName,
                activePinCount: activePinCount,
                emptyMessage: emptyMessage,
                errorMessage: errorMessage,
                activePick: actions.activePick,
                onSearch: actions.onSearch,
                onViewMap: actions.onViewMap,
                onSwitchArea: actions.onSwitchArea
            )
        }
    }
}

struct DirectionTint: View {
    let strength: Double

    var body: some View {
        Color("AppPrimary")
            .opacity(strength)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}
