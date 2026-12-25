//
//  ExploreScreen.swift
//  horizon
//
//  Tab 2 — 6-card multi-active Sidequest swipe deck (~2 Must-See + ~4 Personal),
//  plus ExploreAreaDeckSheet reused by MapScreen's "Explore <Place>" pill.
//  Right swipe = instant pin to map + top-bar morphing "Pinned · Undo" toast.
//  Left swipe = 14-day cooldown via RecentlyPassedStore.
//

import CoreLocation
import MapKit
import SwiftData
import SwiftUI

struct ExploreScreen: View {
    let mapModel: MapScreenModel
    let onOpenMap: () -> Void

    @Environment(WorldStore.self) private var worldStore
    @Environment(ExplorePrefetcher.self) private var prefetcher
    @Environment(\.modelContext) private var modelContext

    @State private var showAreaPicker = false

    private var currentTarget: AreaTarget {
        if let profile = worldStore.profile,
           let coord = profile.exploreCoordinate,
           !profile.exploreAreaName.isEmpty {
            return AreaTarget(
                name: profile.exploreAreaName,
                latitude: coord.latitude,
                longitude: coord.longitude,
                searchRadiusMeters: profile.defaultMobilityRadiusMeters
            )
        }
        return AreaTarget(
            name: mapModel.activeAreaName,
            latitude: mapModel.activeAreaCoordinate.latitude,
            longitude: mapModel.activeAreaCoordinate.longitude,
            searchRadiusMeters: 6_000
        )
    }

    var body: some View {
        SidequestDeckCore(
            target: currentTarget,
            header: { topBar },
            onSwitchArea: { showAreaPicker = true },
            onViewMap: onOpenMap,
            onQuestPinned: { quest in
                mapModel.pendingFocusQuestID = quest.id
            },
            onQuestUnpinned: { quest in
                if mapModel.pendingFocusQuestID == quest.id {
                    mapModel.pendingFocusQuestID = nil
                }
            },
            onPinnedFocus: nil
        )
        .sheet(isPresented: $showAreaPicker) {
            AreaPickerSheet(currentAreaName: currentTarget.name) { area in
                applyNewArea(area)
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var topBar: some View {
        let shortName = AreaLabelFormatter.shortDisplayName(currentTarget.name)
        return HStack(spacing: 10) {
            Button {
                showAreaPicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(Color("AppPrimary"))
                    Text(shortName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color("AppSecondaryText"))
                }
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Color("AppSurface"), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(Color("AppSecondaryText").opacity(0.18), lineWidth: 1)
                )
                .contentShape(Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Explore area: \(shortName)")

            Spacer(minLength: 4)

            if !worldStore.activeQuests.isEmpty {
                Button(action: onOpenMap) {
                    HStack(spacing: 5) {
                        Text("\(worldStore.activeQuests.count) on map")
                            .font(.caption.weight(.bold))
                        Image(systemName: "arrow.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(Color("AppOnPrimary"))
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(Color("AppPrimary"), in: Capsule())
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
                .buttonStyle(PressableButtonStyle())
            }
        }
    }

    private func applyNewArea(_ area: SelectedExploreArea) {
        if let profile = worldStore.profile {
            profile.exploreAreaName = area.name
            profile.exploreLatitude = area.latitude
            profile.exploreLongitude = area.longitude
            profile.updatedAt = .now
            try? modelContext.save()
        }
        mapModel.jumpToArea(
            area,
            pockets: worldStore.fogPockets,
            activePins: worldStore.activePins,
            reducedMotion: false
        )
        let target = AreaTarget(
            name: area.name,
            latitude: area.latitude,
            longitude: area.longitude,
            searchRadiusMeters: worldStore.profile?.defaultMobilityRadiusMeters ?? 6_000
        )
        Task {
            await prefetcher.ensureAreaReady(for: target, forceRefresh: false, worldStore: worldStore, context: modelContext)
            await prefetcher.refreshDailyLiveDropIfNeeded(for: target, worldStore: worldStore, context: modelContext)
        }
    }
}

// MARK: - Modal Sheet Reused by MapScreen's "Explore <Place>" Pill

struct ExploreAreaDeckSheet: View {
    let target: AreaTarget
    let onPinnedFocus: (CLLocationCoordinate2D) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SidequestDeckCore(
            target: target,
            header: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NEARBY")
                            .font(.caption2.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(Color("AppPrimary"))
                        Text(AreaLabelFormatter.shortDisplayName(target.name))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Color("AppPrimaryText"))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color("AppSecondaryText"))
                            .frame(width: 34, height: 34)
                            .background(Color("AppSurface"), in: Circle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Close")
                }
            },
            onSwitchArea: nil,
            onViewMap: { dismiss() },
            onQuestPinned: nil,
            onQuestUnpinned: nil,
            onPinnedFocus: onPinnedFocus
        )
    }
}

// MARK: - Shared Stable-UUID Deck Core

private struct SidequestDeckCore<Header: View>: View {
    let target: AreaTarget
    @ViewBuilder let header: () -> Header
    let onSwitchArea: (() -> Void)?
    let onViewMap: () -> Void
    let onQuestPinned: ((Quest) -> Void)?
    let onQuestUnpinned: ((Quest) -> Void)?
    let onPinnedFocus: ((CLLocationCoordinate2D) -> Void)?

    @Environment(WorldStore.self) private var worldStore
    @Environment(ExplorePrefetcher.self) private var prefetcher
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    @State private var queueIDs: [UUID] = []
    @State private var initialBatchCount = 0
    @State private var dragOffset: CGSize = .zero
    @State private var crossedThreshold = false
    @State private var isAnimatingOut = false

    // Non-blocking top-bar morphing "Pinned · Undo" toast
    @State private var lastPinned: Quest?
    @State private var undoDismissTask: Task<Void, Never>?

    // Single-slot root native modals
    @State private var showPlaceInfo = false
    @State private var placeInfoItem: MKMapItem?
    @State private var lookAroundScene: MKLookAroundScene?
    @State private var showLookAround = false

    private let swipeThreshold: CGFloat = 115
    private let flyOutDistance: CGFloat = 560

    private var loadState: AreaLoadState {
        prefetcher.state(for: target.key)
    }

    private var queuedQuests: [Quest] {
        queueIDs.compactMap { id in
            guard let quest = worldStore.quest(withID: id),
                  quest.status == .available else { return nil }
            return quest
        }
    }

    private var totalDeckCount: Int {
        max(initialBatchCount, queuedQuests.count)
    }

    private var currentCardIndex: Int {
        max(0, totalDeckCount - queuedQuests.count)
    }

    private var slots: [DeckSlot] {
        switch loadState {
        case .loading(let startedAt) where queuedQuests.isEmpty:
            return [.curating(startedAt: startedAt, isCompleting: false)]
        case .completing where queuedQuests.isEmpty:
            return [.curating(startedAt: .now, isCompleting: true)]
        default:
            break
        }

        let offset = currentCardIndex
        var result: [DeckSlot] = queuedQuests.enumerated().map { idx, quest in
            .quest(quest, position: offset + idx + 1)
        }
        result.append(.bookend)
        return result
    }

    private var dragProgress: CGFloat {
        max(-1, min(1, dragOffset.width / swipeThreshold))
    }

    private var emptyMessage: String? {
        if case .empty(let msg) = loadState { return msg }
        return nil
    }

    private var errorMessage: String? {
        if case .failed(let msg) = loadState { return msg }
        return nil
    }

    var body: some View {
        ZStack {
            Color("AppBackground").ignoresSafeArea()

            DirectionTint(strength: Double(max(0, dragProgress)) * 0.08)

            VStack(spacing: 10) {
                header()
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .zIndex(2)

                if !queuedQuests.isEmpty && totalDeckCount > 1 {
                    HStack(spacing: 4) {
                        ForEach(0..<totalDeckCount, id: \.self) { idx in
                            Capsule()
                                .fill(idx <= currentCardIndex ? Color("AppPrimary") : Color("AppSecondaryText").opacity(0.20))
                                .frame(height: 3)
                        }
                    }
                    .padding(.horizontal, 24)
                    .accessibilityHidden(true)
                }

                if let errorMessage, !queuedQuests.isEmpty {
                    SubtleErrorPill(
                        message: errorMessage,
                        onRetry: { refresh(force: true) },
                        onDismiss: { prefetcher.dismissAreaError(for: target.key) }
                    )
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(3)
                }

                DeckStack(
                    slots: slots,
                    totalCount: totalDeckCount,
                    areaName: target.name,
                    activePinCount: worldStore.activeQuests.count,
                    emptyMessage: emptyMessage,
                    errorMessage: errorMessage,
                    dragProgress: dragProgress,
                    dragOffset: dragOffset,
                    gesture: dragGesture,
                    actions: DeckActions(
                        onPass: { pass($0) },
                        onPin: { pin($0) },
                        onOpenPlaceInfo: { openPlaceInfo(for: $0) },
                        onOpenLookAround: { scene in
                            lookAroundScene = scene
                            showLookAround = true
                        },
                        onRefresh: { refresh(force: true) },
                        onViewMap: onViewMap,
                        onSwitchArea: onSwitchArea
                    )
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }

            if let pinned = lastPinned {
                VStack {
                    pinnedUndoToast(for: pinned)
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(6)
            }
        }
        .animation(reducedMotion ? nil : .snappy(duration: 0.24), value: lastPinned?.id)
        .sensoryFeedback(.selection, trigger: crossedThreshold)
        .task(id: target.key) {
            syncQueueFromStore()
            await prefetcher.ensureAreaReady(for: target, forceRefresh: false, worldStore: worldStore, context: modelContext)
            syncQueueFromStore()
        }
        .onChange(of: worldStore.availableQuests.map(\.id)) {
            syncQueueFromStore()
        }
        .mapItemDetailSheet(isPresented: $showPlaceInfo, item: placeInfoItem, displaysMap: true)
        .lookAroundViewer(isPresented: $showLookAround, initialScene: lookAroundScene)
    }

    // MARK: Stable Queue Sync

    private func syncQueueFromStore() {
        let matching = worldStore.availableQuests
            .filter { $0.areaKey == target.key && !$0.isLiveDrop }
            .sorted { lhs, rhs in
                if lhs.discoveryKind != rhs.discoveryKind {
                    return lhs.discoveryKind == .iconic
                }
                return lhs.curatedAt > rhs.curatedAt
            }

        let validSet = Set(matching.map(\.id))
        var updated = queueIDs.filter { validSet.contains($0) }
        for quest in matching where !updated.contains(quest.id) {
            updated.append(quest.id)
        }
        queueIDs = updated
        if initialBatchCount < updated.count || updated.isEmpty {
            initialBatchCount = updated.count
        }
        PlaceSnapshotService.shared.prewarm(quests: matching)
    }

    // MARK: Drag Gesture

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard !isAnimatingOut, !queuedQuests.isEmpty else { return }
                dragOffset = value.translation
                crossedThreshold = abs(value.translation.width) > swipeThreshold
            }
            .onEnded { value in
                crossedThreshold = false
                guard !isAnimatingOut, let top = queuedQuests.first else { return }
                let projected = value.predictedEndTranslation.width
                if value.translation.width > swipeThreshold || projected > swipeThreshold * 2.4 {
                    pin(top)
                } else if value.translation.width < -swipeThreshold || projected < -swipeThreshold * 2.4 {
                    pass(top)
                } else {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    // MARK: Pin / Pass / Undo

    private func pin(_ quest: Quest) {
        guard !isAnimatingOut else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        flyOut(toX: flyOutDistance) {
            quest.pinToMap()
            try? modelContext.save()
            queueIDs.removeAll { $0 == quest.id }
            worldStore.refresh()
            onQuestPinned?(quest)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            showUndoToast(for: quest)
        }
    }

    private func pass(_ quest: Quest) {
        guard !isAnimatingOut else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        flyOut(toX: -flyOutDistance) {
            RecentlyPassedStore.record(
                identifier: quest.mkMapItemIdentifier,
                name: quest.placeDisplayName,
                coordinate: quest.coordinate
            )
            queueIDs.removeAll { $0 == quest.id }
            modelContext.delete(quest)
            try? modelContext.save()
            worldStore.refresh()
        }
    }

    private func flyOut(toX targetX: CGFloat, completion: @escaping () -> Void) {
        isAnimatingOut = true
        if reducedMotion {
            dragOffset = .zero
            completion()
            isAnimatingOut = false
            return
        }
        withAnimation(.easeOut(duration: 0.24)) {
            dragOffset = CGSize(width: targetX, height: dragOffset.height * 0.4)
        }
        Task {
            try? await Task.sleep(for: .milliseconds(160))
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                completion()
                dragOffset = .zero
            }
            isAnimatingOut = false
        }
    }

    private func showUndoToast(for quest: Quest) {
        undoDismissTask?.cancel()
        lastPinned = quest
        undoDismissTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            lastPinned = nil
        }
    }

    private func undoLastPin(_ quest: Quest) {
        undoDismissTask?.cancel()
        lastPinned = nil
        quest.unpin()
        try? modelContext.save()
        if !queueIDs.contains(quest.id) {
            queueIDs.insert(quest.id, at: 0)
        }
        onQuestUnpinned?(quest)
        worldStore.refresh()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func pinnedUndoToast(for quest: Quest) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "mappin.circle.fill")
                .foregroundStyle(Color("AppPrimary"))
            Text("Pinned \(quest.placeDisplayName)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color("AppPrimaryText"))
                .lineLimit(1)

            Spacer(minLength: 4)

            if let onPinnedFocus {
                Button("Show") {
                    lastPinned = nil
                    onPinnedFocus(quest.coordinate)
                }
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color("AppPrimary"))
            }

            Button("Undo") {
                undoLastPin(quest)
            }
            .font(.footnote.weight(.bold))
            .foregroundStyle(Color("AppPrimaryText"))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color("AppBackground"), in: Capsule())
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(Color("AppSurface"), in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color("AppSecondaryText").opacity(0.18), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
    }

    private func refresh(force: Bool) {
        Task {
            await prefetcher.ensureAreaReady(for: target, forceRefresh: force, worldStore: worldStore, context: modelContext)
            syncQueueFromStore()
        }
    }

    private func openPlaceInfo(for quest: Quest) {
        Task {
            placeInfoItem = await MKMapItemHydrator.shared.resolve(
                identifierRaw: quest.mkMapItemIdentifier,
                fallbackCoordinate: quest.coordinate,
                fallbackName: quest.placeDisplayName,
                onIdentifierRotated: { latest in
                    quest.mkMapItemIdentifier = latest
                    quest.updatedAt = .now
                    try? modelContext.save()
                }
            )
            showPlaceInfo = true
        }
    }
}
