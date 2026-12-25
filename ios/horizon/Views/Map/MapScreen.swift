//
//  MapScreen.swift
//  horizon
//
//  Tab 1 — Horizon's world-unlock map home screen.
//  - SatelliteMap isolated with .ignoresSafeArea(.all) (keyboard-safe)
//  - Top HUD strictly for Orientation (Area Selector + City/Region/Globe switcher)
//  - Single mutually-exclusive bottom dock slot (FloatingSidequestCard /
//    ActiveQuestsTray / contextual dark-glass pill)
//  - Single-slot root native modals (AreaPickerSheet, .mapItemDetailSheet,
//    CameraPicker, ExploreAreaDeckSheet) — zero nesting.
//

import CoreLocation
import MapKit
import SwiftData
import SwiftUI

struct MapScreen: View {
    let model: MapScreenModel
    @Binding var selectedTab: MainTabView.AppTab
    let onOpenMemory: (Quest) -> Void

    @Environment(WorldStore.self) private var worldStore
    @Environment(ExplorePrefetcher.self) private var prefetcher
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage("horizon.didDismissFogHint") private var didDismissFogHint = false

    @State private var visible = false
    @State private var completionModel = CompletionFlowModel()

    // Non-modal bottom dock state (strictly mutually exclusive)
    @State private var spotPreviewQuest: Quest?
    @State private var lastScoutedSpotCoord: CLLocationCoordinate2D?
    @State private var showActiveTray = false

    // Single-slot root modal state (NEVER nested inside a sheet!)
    @State private var showAreaPicker = false
    @State private var showCamera = false
    @State private var showPlaceInfo = false
    @State private var placeInfoItem: MKMapItem?
    @State private var areaDeckTarget: AreaTarget?

    private var mapAvailable: Bool { model.camera.failure == nil }

    private var selectedActiveQuest: Quest? {
        guard let id = model.selectedPinID else { return nil }
        return worldStore.quest(withID: id)
    }

    private var floatingCardMode: FloatingSidequestCard.Mode? {
        if let spot = spotPreviewQuest {
            return .spotPreview(spot)
        }
        if let active = selectedActiveQuest, active.status != .completed {
            return .activeOrLive(active)
        }
        return nil
    }

    private var revealPocket: FogPocketSnapshot? {
        visible && selectedTab == .map ? model.pendingReveal : nil
    }

    private var isExploringSpot: Bool {
        if case .loading = prefetcher.spotLoadState { return true }
        return false
    }

    var body: some View {
        GeometryReader { outerProxy in
            ZStack {
                // 1. Isolated full-bleed satellite map (ignores .keyboard so typing notes never jumps the map!)
                GeometryReader { proxy in
                    if mapAvailable {
                        SatelliteMap(
                            model: model,
                            worldStore: worldStore,
                            reducedMotion: reducedMotion,
                            bottomInset: proxy.safeAreaInsets.bottom
                        )
                        .ignoresSafeArea(.all)
                    } else {
                        unavailableView
                    }
                }
                .ignoresSafeArea(.all)

                // 2. Top Orientation HUD + Bottom Floating Dock (avoids keyboard cleanly for inline note)
                VStack(spacing: 0) {
                    MapControls(
                        model: model,
                        worldStore: worldStore,
                        mapAvailable: mapAvailable,
                        onOpenAreaPicker: { showAreaPicker = true }
                    )
                    .padding(.horizontal, 18)
                    .padding(.top, 8)

                    Spacer(minLength: 8)

                    if let cardMode = floatingCardMode {
                        FloatingSidequestCard(
                            mode: cardMode,
                            maxCardHeight: outerProxy.size.height * 0.48,
                            completion: completionModel,
                            onOpenPlaceInfo: { quest in openPlaceInfo(for: quest) },
                            onOpenDirections: { quest in openDirections(for: quest) },
                            onOpenCamera: { showCamera = true },
                            onPinSpot: { quest in pinSpotPreview(quest) },
                            onComplete: { quest in completeSidequest(quest) },
                            onRemoveFromMap: { quest in removeFromMap(quest) },
                            onDismiss: { dismissBottomOverlay() }
                        )
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else if showActiveTray {
                        ActiveQuestsTray(
                            pinnedQuests: worldStore.activeQuests,
                            liveDrops: worldStore.liveDrops,
                            maxTrayHeight: outerProxy.size.height * 0.42,
                            onSelectQuest: { quest in focusAndOpen(quest) },
                            onDismiss: { showActiveTray = false }
                        )
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        bottomFloatingPill
                            .environment(\.colorScheme, .dark)
                            .padding(.horizontal, 18)
                            .padding(.bottom, 26)
                            .transition(.opacity)
                    }
                }
                .animation(reducedMotion ? nil : .snappy(duration: 0.24), value: floatingCardMode != nil)
                .animation(reducedMotion ? nil : .snappy(duration: 0.24), value: showActiveTray)
                .animation(reducedMotion ? nil : .snappy(duration: 0.22), value: model.tappedDimCoordinate != nil)
                .animation(reducedMotion ? nil : .snappy(duration: 0.22), value: isExploringSpot)
            }
        }
        .background { Color("AppBackground").ignoresSafeArea() }
        .onAppear {
            visible = true
            wireMapCallbacks()
            model.syncInitialProfileArea(
                worldStore.profile,
                pockets: worldStore.fogPockets,
                activePins: worldStore.activePins,
                reducedMotion: reducedMotion
            )
            consumeExploreFocusIfNeeded()
        }
        .onChange(of: selectedTab) { _, tab in
            if tab == .map {
                consumeExploreFocusIfNeeded()
            }
        }
        .onChange(of: worldStore.profile?.exploreAreaName) {
            model.syncProfileAreaChange(
                worldStore.profile,
                pockets: worldStore.fogPockets,
                activePins: worldStore.activePins,
                reducedMotion: reducedMotion
            )
        }
        .onChange(of: visible && selectedTab == .map && scenePhase == .active && !reducedMotion) { _, active in
            model.camera.animateFog = active
            if !active && model.pendingReveal == nil { model.finishReveal() }
        }
        .onDisappear {
            visible = false
            model.camera.animateFog = false
        }
        // Reveal choreography: frame unlocked pocket -> settle -> trigger 1.2s GPU SDF wave!
        .task(id: revealPocket?.id) {
            guard let pocket = revealPocket else { return }
            let placeName = worldStore.quest(withID: pocket.id)?.placeDisplayName ?? "Area"
            model.frameForReveal(pocket, reducedMotion: reducedMotion)
            if !reducedMotion {
                try? await Task.sleep(for: .milliseconds(320))
                guard !Task.isCancelled else { return }
            }
            model.beginReveal(pocket, animated: !reducedMotion, placeName: placeName)
        }
        // Single-slot root native modals (NEVER nested inside another sheet!)
        .sheet(isPresented: $showAreaPicker) {
            AreaPickerSheet(currentAreaName: worldStore.profile?.exploreAreaName ?? model.activeAreaName) { area in
                applyNewExploreArea(area)
            }
            .presentationDetents([.medium, .large])
        }
        .mapItemDetailSheet(isPresented: $showPlaceInfo, item: placeInfoItem, displaysMap: false)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                completionModel.add(image)
            }
            .ignoresSafeArea()
        }
        .sheet(item: $areaDeckTarget) { target in
            ExploreAreaDeckSheet(
                target: target,
                onPinnedFocus: { coord in
                    areaDeckTarget = nil
                    model.focusPin(at: coord, offsetForCard: false, reducedMotion: reducedMotion)
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: Contextual Bottom Floating Pill (Always Smoked Dark Glass Over Satellite)

    @ViewBuilder
    private var bottomFloatingPill: some View {
        if !mapAvailable || model.pendingReveal != nil {
            EmptyView()
        } else if isExploringSpot {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color("AppMapAccent"))
                Text("Exploring this spot…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Button {
                    prefetcher.cancelSpot()
                    model.tappedDimCoordinate = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(6)
                }
                .accessibilityLabel("Cancel")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .liquidGlass(in: Capsule())
        } else if let dimCoord = model.tappedDimCoordinate {
            HStack(spacing: 10) {
                Button {
                    Task { await exploreDimSpot(at: dimCoord) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(Color("AppMapAccent"))
                        Text("Explore this spot")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)

                Button {
                    model.tappedDimCoordinate = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(6)
                }
                .accessibilityLabel("Dismiss tap")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .liquidGlass(in: Capsule())
        } else if case .empty(let msg) = prefetcher.spotLoadState {
            SubtleErrorPill(message: msg, onDismiss: { prefetcher.cancelSpot() })
        } else if case .failed(let msg) = prefetcher.spotLoadState {
            SubtleErrorPill(
                message: msg,
                onRetry: lastScoutedSpotCoord.map { coord in
                    { Task { await exploreDimSpot(at: coord) } }
                },
                onDismiss: { prefetcher.cancelSpot() }
            )
        } else if model.camera.perspective == .nearby {
            nearbyBottomDock
        }
    }

    @ViewBuilder
    private var nearbyBottomDock: some View {
        let homeTarget = currentHomeAreaTarget()
        let homeState = prefetcher.state(for: homeTarget.key)
        let pinned = worldStore.activeQuests
        let live = worldStore.liveDrops
        let hasItems = !pinned.isEmpty || !live.isEmpty

        if case .failed(let msg) = homeState, !hasItems {
            SubtleErrorPill(
                message: msg,
                onRetry: {
                    Task {
                        await prefetcher.ensureAreaReady(for: homeTarget, forceRefresh: true, worldStore: worldStore, context: modelContext)
                    }
                },
                onDismiss: { prefetcher.dismissAreaError(for: homeTarget.key) }
            )
        } else if let liveErr = prefetcher.liveDropError, !hasItems {
            SubtleErrorPill(
                message: liveErr,
                onRetry: {
                    Task {
                        await prefetcher.refreshDailyLiveDropIfNeeded(for: homeTarget, worldStore: worldStore, context: modelContext)
                    }
                },
                onDismiss: { prefetcher.dismissLiveDropError() }
            )
        } else if model.showExploreThisAreaPill && hasItems {
            HStack(spacing: 10) {
                exploreHereButton
                compactActiveButton(pinned: pinned, live: live)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } else if model.showExploreThisAreaPill {
            exploreHereButton
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } else if hasItems {
            activeQuestsPill(pinned: pinned, live: live)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } else if worldStore.completedQuests.isEmpty && !didDismissFogHint {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color("AppMapAccent"))
                Text("Tap any dark area to explore")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                Button {
                    didDismissFogHint = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(4)
                }
                .accessibilityLabel("Dismiss hint")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .liquidGlass(in: Capsule())
        }
    }

    private var exploreHereButton: some View {
        let title = model.pannedAreaName.map { "Explore \($0)" } ?? "Explore this area"
        return Button {
            let target = model.currentViewportAreaTarget()
            model.markCurrentViewportExplored()
            areaDeckTarget = target
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "safari.fill")
                    .foregroundStyle(Color("AppMapAccent"))
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Capsule())
        }
        .liquidGlass(in: Capsule())
        .buttonStyle(PressableButtonStyle())
    }

    private func compactActiveButton(pinned: [Quest], live: [Quest]) -> some View {
        Button {
            handleActivePillTap(pinned: pinned, live: live)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: pinned.isEmpty ? "bolt.fill" : "flag.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("AppMapAccent"))
                Text("\(pinned.isEmpty ? live.count : pinned.count)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                Image(systemName: "chevron.up")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .contentShape(Capsule())
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
        .liquidGlass(in: Capsule())
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(pinned.isEmpty ? "\(live.count) Live Drop on map" : "\(pinned.count) pinned Sidequests")
    }

    private func activeQuestsPill(pinned: [Quest], live: [Quest]) -> some View {
        Button {
            handleActivePillTap(pinned: pinned, live: live)
        } label: {
            HStack(spacing: 8) {
                if pinned.count == 1 && live.isEmpty, let only = pinned.first {
                    Image(systemName: "flag.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppMapAccent"))
                    Text(only.placeLine)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                } else if pinned.isEmpty && live.count == 1, let only = live.first {
                    Image(systemName: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppMapAccent"))
                    Text("Live Drop · \(only.placeDisplayName)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                } else {
                    Image(systemName: pinned.isEmpty ? "bolt.fill" : "flag.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppMapAccent"))
                    Text(pinned.isEmpty ? "\(live.count) Live Drops" : "\(pinned.count) Pinned")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    if !pinned.isEmpty && !live.isEmpty {
                        Image(systemName: "bolt.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color("AppMapAccent").opacity(0.85))
                    }
                    Image(systemName: "chevron.up")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.65))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Capsule())
        }
        .liquidGlass(in: Capsule())
        .buttonStyle(PressableButtonStyle())
    }

    private func handleActivePillTap(pinned: [Quest], live: [Quest]) {
        if pinned.count == 1 && live.isEmpty, let only = pinned.first {
            focusAndOpen(only)
        } else if pinned.isEmpty && live.count == 1, let only = live.first {
            focusAndOpen(only)
        } else {
            spotPreviewQuest = nil
            model.selectedPinID = nil
            model.tappedDimCoordinate = nil
            showActiveTray = true
        }
    }

    private var unavailableView: some View {
        ContentUnavailableView {
            Label("Map unavailable", systemImage: "map")
        } description: {
            Text(model.camera.failure ?? "Check your connection and try again.")
        } actions: {
            Button("Retry") { model.camera.failure = nil }
                .buttonStyle(.borderedProminent)
        }
    }

    // MARK: Actions & Wiring

    private func wireMapCallbacks() {
        model.onTapActivePin = { id in
            showActiveTray = false
            spotPreviewQuest = nil
            model.tappedDimCoordinate = nil
            prefetcher.cancelSpot()
            if model.selectedPinID != id {
                completionModel.reset()
                model.selectedPinID = id
            }
            if let q = worldStore.quest(withID: id) {
                model.focusPin(at: q.coordinate, offsetForCard: true, reducedMotion: reducedMotion)
            }
        }

        model.onTapCompletedPin = { id in
            dismissBottomOverlay()
            if let quest = worldStore.quest(withID: id) {
                onOpenMemory(quest)
            }
        }

        model.onTapDimFog = { coord in
            if floatingCardMode != nil || showActiveTray {
                dismissBottomOverlay()
                return
            }
            didDismissFogHint = true
            prefetcher.cancelSpot()
            model.tappedDimCoordinate = coord
        }
    }

    private func focusAndOpen(_ quest: Quest) {
        showActiveTray = false
        spotPreviewQuest = nil
        model.tappedDimCoordinate = nil
        completionModel.reset()
        model.selectedPinID = quest.id
        model.focusPin(at: quest.coordinate, offsetForCard: true, reducedMotion: reducedMotion)
    }

    private func consumeExploreFocusIfNeeded() {
        guard let id = model.consumePendingFocusQuestID(),
              let quest = worldStore.quest(withID: id) else { return }
        dismissBottomOverlay()
        model.focusPin(at: quest.coordinate, offsetForCard: false, reducedMotion: reducedMotion)
    }

    private func exploreDimSpot(at coord: CLLocationCoordinate2D) async {
        lastScoutedSpotCoord = coord
        if let spot = await prefetcher.generateSpotSidequest(at: coord, worldStore: worldStore, context: modelContext) {
            model.tappedDimCoordinate = nil
            spotPreviewQuest = spot
            model.focusPin(at: spot.coordinate, offsetForCard: true, reducedMotion: reducedMotion)
        }
    }

    private func pinSpotPreview(_ quest: Quest) {
        didDismissFogHint = true
        quest.pinToMap()
        try? modelContext.save()
        worldStore.refresh()
        spotPreviewQuest = nil
        completionModel.reset()
        model.selectedPinID = quest.id
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func completeSidequest(_ quest: Quest) {
        guard completionModel.complete(quest: quest, in: modelContext) else { return }
        didDismissFogHint = true
        let needsGeo = quest.countryCode == nil || (quest.countryCode == "US" && quest.admin1Code == nil)
        dismissBottomOverlay()
        model.queueReveal(for: quest)
        worldStore.refresh()

        if needsGeo {
            Task {
                let tags = await WorldAtlas.shared.tagOffline(coordinate: quest.coordinate)
                quest.countryCode = tags.countryCode
                quest.admin1Code = tags.admin1Code
                quest.macroRegionCode = tags.macroRegionCode
                try? modelContext.save()
                worldStore.refresh()
            }
        }
    }

    private func removeFromMap(_ quest: Quest) {
        if quest.isLiveDrop {
            RecentlyPassedStore.record(
                identifier: quest.mkMapItemIdentifier,
                name: quest.placeDisplayName,
                coordinate: quest.coordinate
            )
            modelContext.delete(quest)
        } else {
            quest.unpin()
        }
        try? modelContext.save()
        worldStore.refresh()
        dismissBottomOverlay()
    }

    private func dismissBottomOverlay() {
        showActiveTray = false
        spotPreviewQuest = nil
        model.selectedPinID = nil
        model.tappedDimCoordinate = nil
        completionModel.reset()
    }

    private func openPlaceInfo(for quest: Quest) {
        Task {
            placeInfoItem = await MKMapItemHydrator.shared.resolve(
                identifierRaw: quest.mkMapItemIdentifier,
                fallbackCoordinate: quest.coordinate,
                fallbackName: quest.placeDisplayName,
                onIdentifierRotated: { latestID in
                    quest.mkMapItemIdentifier = latestID
                    quest.updatedAt = .now
                    try? modelContext.save()
                }
            )
            showPlaceInfo = true
        }
    }

    private func openDirections(for quest: Quest) {
        Task {
            let item = await MKMapItemHydrator.shared.resolve(
                identifierRaw: quest.mkMapItemIdentifier,
                fallbackCoordinate: quest.coordinate,
                fallbackName: quest.placeDisplayName,
                onIdentifierRotated: { latestID in
                    quest.mkMapItemIdentifier = latestID
                    quest.updatedAt = .now
                    try? modelContext.save()
                }
            )
            item.openInMaps(launchOptions: [
                MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault
            ])
        }
    }

    private func applyNewExploreArea(_ area: SelectedExploreArea) {
        if let profile = worldStore.profile {
            profile.exploreAreaName = area.name
            profile.exploreLatitude = area.latitude
            profile.exploreLongitude = area.longitude
            profile.updatedAt = .now
            try? modelContext.save()
        }
        model.jumpToArea(
            area,
            pockets: worldStore.fogPockets,
            activePins: worldStore.activePins,
            reducedMotion: reducedMotion
        )
        let target = AreaTarget(
            name: area.name,
            latitude: area.latitude,
            longitude: area.longitude,
            searchRadiusMeters: worldStore.profile?.defaultMobilityRadiusMeters ?? 6_000
        )
        prefetcher.scheduleDebouncedPrefetch(for: target, worldStore: worldStore, context: modelContext)
        Task {
            await prefetcher.refreshDailyLiveDropIfNeeded(for: target, worldStore: worldStore, context: modelContext)
        }
    }

    private func currentHomeAreaTarget() -> AreaTarget {
        AreaTarget(
            name: model.activeAreaName,
            latitude: model.activeAreaCoordinate.latitude,
            longitude: model.activeAreaCoordinate.longitude,
            searchRadiusMeters: worldStore.profile?.defaultMobilityRadiusMeters ?? 6_000
        )
    }
}

extension AreaTarget: Identifiable {
    var id: String { key }
}
