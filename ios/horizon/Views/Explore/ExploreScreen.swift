//
//  ExploreScreen.swift
//  horizon
//
//  Tab 2 — 6-card multi-active Sidequest swipe deck (~2 Must-See + ~4 Personal),
//  plus ExploreAreaDeckSheet reused by MapScreen's "Explore <Place>" pill.
//  Right swipe = instant pin to map + top-bar morphing "Pinned · Undo" toast.
//  Left swipe = 10-day cooldown via RecentlyPassedStore.
//

import CoreLocation
import MapKit
import SwiftData
import SwiftUI

struct ExploreScreen: View {
    let mapModel: MapScreenModel
    let onOpenMap: () -> Void
    let onGo: (Quest) -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    @Environment(WorldStore.self) private var worldStore
    @Environment(\.modelContext) private var modelContext

    @State private var showAreaPicker = false

    @State private var nearby: AreaTarget?
    @State private var locator = CurrentAreaLocator()
    @State private var locating = false
    @State private var locationUnavailable = false

    private var currentTarget: AreaTarget {
        nearby ?? AreaTarget.saved(worldStore.profile) ?? AreaTarget(
            name: mapModel.activeAreaName,
            latitude: mapModel.activeAreaCoordinate.latitude,
            longitude: mapModel.activeAreaCoordinate.longitude,
            searchRadiusMeters: 6_000
        )
    }

    var body: some View {
        SidequestDeckCore(
            base: currentTarget,
            header: { topBar },
            onSwitchArea: { showAreaPicker = true },
            onViewMap: onOpenMap,
            onGo: onGo
        )
        .id(currentTarget)
        .onChange(of: mapModel.locationAuthorization) { _, status in
            if status == .denied || status == .restricted { nearby = nil }
        }
        .onAppear {
            guard let nearby, let fix = mapModel.userLocation, !locating else { return }
            if MKMapPoint(fix).distance(to: MKMapPoint(nearby.coordinate)) > 500 { locate() }
        }
        .alert("Location unavailable", isPresented: $locationUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enable location for Horizon in Settings or choose a city for For You.")
        }
        .sheet(isPresented: $showAreaPicker) {
            AreaPickerSheet(currentAreaName: worldStore.profile?.exploreAreaName ?? currentTarget.name) { area in
                applyNewArea(area)
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var topBar: some View {
        let shortName = AreaLabelFormatter.shortDisplayName(currentTarget.name)
        return HStack {
            Button {
                showAreaPicker = true
            } label: {
                Text(shortName)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Image(systemName: "chevron.down").font(.caption)
            }
            .accessibilityLabel("Change area, \(shortName)")
            Spacer(minLength: 0)
            if locating {
                ProgressView("Locating…")
            } else {
                Picker("Discovery mode", selection: Binding(
                    get: { nearby != nil },
                    set: { useNearby in
                        if useNearby { locate() } else { nearby = nil }
                    }
                )) {
                    Text("For You").tag(false)
                    Text("Near Me").tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.plain)
        .frame(height: 40)
        .disabled(locating)
    }

    private func locate() {
        locating = true
        Task {
            defer { locating = false }
            guard let fix = await locator.locateCurrentArea() else {
                nearby = nil
                locationUnavailable = true
                return
            }
            nearby = .nearby(fix)
        }
    }

    private func applyNewArea(_ area: SelectedExploreArea) {
        nearby = nil
        if let profile = worldStore.profile {
            profile.exploreIncludesMetro = area.includesMetro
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
            reducedMotion: reducedMotion
        )
    }
}

// MARK: - Modal Sheet Reused by MapScreen's "Explore <Place>" Pill

struct ExploreAreaDeckSheet: View {
    let target: AreaTarget
    let onGo: (Quest) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SidequestDeckCore(
            base: target,
            header: {
                HStack {
                    Text(AreaLabelFormatter.shortDisplayName(target.name))
                        .font(.headline)
                        .lineLimit(1)
                    Spacer()
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .tint(.primary)
                }
                .frame(height: 38)
            },
            onSwitchArea: nil,
            onViewMap: { dismiss() },
            onGo: onGo
        )
    }
}

// MARK: - Shared Stable-UUID Deck Core

private struct SidequestDeckCore<Header: View>: View {
    let base: AreaTarget
    @State private var activePick: QuickPick?
    @State private var searching = false

    private var target: AreaTarget {
        var area = base
        area.pick = activePick
        return area
    }

    @ViewBuilder let header: () -> Header
    let onSwitchArea: (() -> Void)?
    let onViewMap: () -> Void
    let onGo: (Quest) -> Void

    @Environment(WorldStore.self) private var worldStore
    @Environment(ExplorePrefetcher.self) private var prefetcher
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    @State private var queueIDs: [UUID] = []
    @State private var initialBatchCount = 0
    @State private var dragOffset: CGSize = .zero
    @State private var crossedThreshold = false
    @State private var isAnimatingOut = false

    // Only the last pin can be undone from the deck.
    @State private var pinFailed = false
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
        if searching { return [.bookend] }
        switch loadState {
        case .loading:
            return [.curating]
        case .completing where queuedQuests.isEmpty:
            return [.curating]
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
                HStack(spacing: 6) {
                    header()
                    if !queuedQuests.isEmpty {
                        Button(searching ? "Back to cards" : "Search Sidequests",
                               systemImage: searching ? "xmark" : "magnifyingglass") {
                            searching.toggle()
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .tint(activePick == nil ? .primary : Color("AppPrimary"))
                        .accessibilityValue(activePick?.label ?? "")
                        .disabled(isAnimatingOut)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .zIndex(2)

                if !searching && !queuedQuests.isEmpty && totalDeckCount > 1 {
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

                if let errorMessage = errorMessage ?? emptyMessage, !queuedQuests.isEmpty, !searching {
                    SubtleErrorPill(
                        message: errorMessage,
                        onRetry: { refresh() },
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
                    nearbyOrigin: target.scope == .nearby ? target.coordinate : nil,
                    activePinCount: worldStore.activeQuests.count,
                    emptyMessage: emptyMessage,
                    errorMessage: errorMessage,
                    dragProgress: dragProgress,
                    dragOffset: dragOffset,
                    gesture: dragGesture,
                    actions: DeckActions(
                        onPass: { pass($0) },
                        onPin: { pin($0) },
                        onGo: { pin($0, open: true) },
                        onOpenPlaceInfo: { openPlaceInfo(for: $0) },
                        onOpenLookAround: { scene in
                            lookAroundScene = scene
                            showLookAround = true
                        },
                        activePick: activePick,
                        onSearch: submit,
                        onViewMap: onViewMap,
                        onSwitchArea: onSwitchArea
                    )
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }

            if let pinned = lastPinned, pinned.status == .active {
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
        .alert("Couldn’t pin this Sidequest. Please try again.", isPresented: $pinFailed) {}
        .task(id: target.key) {
            lastPinned = nil
            syncQueueFromStore()
            await prefetcher.ensureAreaReady(for: target, forceRefresh: false, worldStore: worldStore, context: modelContext)
            guard !Task.isCancelled else { return }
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
        let matching = prefetcher.cards(for: target, in: worldStore)
            .sorted { $0.curatedAt < $1.curatedAt }

        let validSet = Set(matching.map(\.id))
        var updated = queueIDs.filter { validSet.contains($0) }
        for quest in matching where !updated.contains(quest.id) {
            updated.append(quest.id)
        }
        if initialBatchCount < updated.count || validSet.isDisjoint(with: queueIDs) {
            initialBatchCount = updated.count
        }
        queueIDs = updated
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

    private func pin(_ quest: Quest, open: Bool = false) {
        guard !isAnimatingOut else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if open {
            lastPinned = nil
            if savePin(quest) { onGo(quest) }
        } else {
            flyOut(toX: flyOutDistance) {
                if savePin(quest) { showUndoToast(for: quest) }
            }
        }
    }

    private func savePin(_ quest: Quest) -> Bool {
        quest.pinToMap()
        do {
            try modelContext.save()
        } catch {
            quest.unpin()
            pinFailed = true
            return false
        }
        queueIDs.removeAll { $0 == quest.id }
        worldStore.refresh()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        return true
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

    private func submit(_ pick: QuickPick?) {
        searching = false
        if activePick == pick {
            refresh()
        } else {
            queueIDs = []
            initialBatchCount = 0
            activePick = pick
        }
    }

    private func refresh() {
        let requested = target
        Task {
            await prefetcher.ensureAreaReady(for: requested, forceRefresh: true, worldStore: worldStore, context: modelContext)
            guard requested == target else { return }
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
