//
//  DeckStack.swift
//  horizon
//
//  Stable-UUID swipe-deck machinery for Explore & Map "Explore this area".
//  Replaces legacy modulo indexing so popping/undoing cards never causes
//  visual jumps. Renders the sculpted "Curating Card" inside the exact
//  same rounded card frame whenever generation is in flight.
//

import MapKit
import SwiftUI

enum DeckSlot: Identifiable {
    case curating(startedAt: Date, isCompleting: Bool)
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
    let onOpenPlaceInfo: (Quest) -> Void
    let onOpenLookAround: (MKLookAroundScene) -> Void
    let onRefresh: () -> Void
    let onViewMap: () -> Void
    let onSwitchArea: (() -> Void)?
}

struct DeckStack<SwipeGesture: Gesture>: View {
    let slots: [DeckSlot]
    let totalCount: Int
    let areaName: String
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

                    slotView(for: item.slot, isTop: isTop)
                        .frame(width: geo.size.width, height: max(200, geo.size.height - 12))
                        .background(
                            RoundedRectangle(cornerRadius: 32, style: .continuous)
                                .fill(Color("AppSurface"))
                                .shadow(color: .black.opacity(0.07 * shadowStrength), radius: 4, y: 3)
                                .shadow(color: .black.opacity(0.18 * shadowStrength), radius: 22, y: 14)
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
    private func slotView(for slot: DeckSlot, isTop: Bool) -> some View {
        switch slot {
        case .curating(let startedAt, let isCompleting):
            CuratingDeckCard(
                areaName: areaName,
                startedAt: startedAt,
                isCompleting: isCompleting
            )

        case .quest(let quest, let position):
            SwipeQuestCard(
                quest: quest,
                position: position,
                total: max(totalCount, position),
                dragProgress: isTop ? dragProgress : 0,
                onPass: { actions.onPass(quest) },
                onPin: { actions.onPin(quest) },
                onOpenPlaceInfo: { actions.onOpenPlaceInfo(quest) },
                onOpenLookAround: actions.onOpenLookAround
            )

        case .bookend:
            BaseCard(
                areaName: areaName,
                activePinCount: activePinCount,
                emptyMessage: emptyMessage,
                errorMessage: errorMessage,
                onRefresh: actions.onRefresh,
                onViewMap: actions.onViewMap,
                onSwitchArea: actions.onSwitchArea
            )
        }
    }
}

/// Sculpted, minimalistic premium loading card rendered right inside the
/// deck frame when a fresh set is being curated (never a bare spinner!).
private struct CuratingDeckCard: View {
    let areaName: String
    let startedAt: Date
    let isCompleting: Bool

    var body: some View {
        ZStack {
            BreathingGlow()
                .frame(width: 280, height: 280)
                .opacity(0.75)

            VStack(spacing: 18) {
                Spacer()

                Eyebrow(text: areaName.isEmpty ? "EXPLORING" : areaName.uppercased(), color: Color("AppPrimary"))

                Text("Curating your Sidequests.")
                    .font(.title.weight(.bold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .multilineTextAlignment(.center)

                Text("Blending must-see local icons with spots tailored to your taste.")
                    .font(.subheadline)
                    .foregroundStyle(Color("AppSecondaryText"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)

                CuratingProgressView(startedAt: startedAt, isComplete: isCompleting)
                    .padding(.top, 16)

                Spacer()
            }
            .padding(.horizontal, 28)
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(Color("AppSurface"))
        )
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
