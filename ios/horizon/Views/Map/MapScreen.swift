//
//  MapScreen.swift
//  horizon
//
//  Tab 1 — Horizon's world-unlock map home screen.
//  Uses the Stage 4A Hybrid choreography:
//  - SatelliteMap isolated with .ignoresSafeArea(.all) (including .keyboard!)
//  - Non-modal FloatingSidequestCard above Tab Bar for Active, Live Drop & Spot taps
//  - Single-slot root native modals (.mapItemDetailSheet, AreaPickerSheet,
//    CameraPicker, and "Explore this area" 6-card modal deck) — zero nesting!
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

    @State private var visible = false
    @State private var completionModel = CompletionFlowModel()

    // Non-modal floating card state
    @State private var spotPreviewQuest: Quest?
    @State private var lastScoutedSpotCoord: CLLocationCoordinate2D?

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

    private var isScoutingSpot: Bool {
        if case .loading = prefetcher.spotLoadState { return true }
        return false
    }

    var body: some View {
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

            // 2. HUD + Floating Bottom Chrome (avoids keyboard cleanly for inline note)
            VStack(spacing: 0) {
                MapControls(
                    model: model,
                    worldStore: worldStore,
                    mapAvailable: mapAvailable,
                    onOpenAreaPicker: { showAreaPicker = true },
                    onOpenExplore: { selectedTab = .explore }
                )
                .padding(.horizontal, 18)
                .padding(.top, 8)

                Spacer(minLength: 8)

                if let cardMode = floatingCardMode {
                    FloatingSidequestCard(
                        mode: cardMode,
                        completion: completionModel,
                        onOpenPlaceInfo: { quest in openPlaceInfo(for: quest) },
                        onOpenCamera: { showCamera = true },
                        onPinSpot: { quest in pinSpotPreview(quest) },
                        onComplete: { quest in completeSidequest(quest) },
                        onRemoveFromMap: { quest in removeFromMap(quest) },
                        onDismiss: { dismissFloatingCard() }
                    )
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    bottomFloatingPill
                        .padding(.horizontal, 20)
                        .padding(.bottom, 28)
                        .transition(.opacity)
                }
            }
            .animation(reducedMotion ? nil : .snappy(duration: 0.24), value: floatingCardMode != nil)
            .animation(reducedMotion ? nil : .snappy(duration: 0.22), value: model.tappedDimCoordinate != nil)
            .animation(reducedMotion ? nil : .snappy(duration: 0.22), value: isScoutingSpot)
        }
        .background { AmbientBackground() }
        .onAppear {
            visible = true
            wireMapCallbacks()
            model.syncInitialProfileArea(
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
            AreaPickerSheet(currentAreaName: model.activeAreaName) { area in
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
                    model.focusPin(at: coord, reducedMotion: reducedMotion)
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: Contextual Bottom Floating Pill (Self-Discoverable, Minimalistic Loading)

    @ViewBuilder
    private var bottomFloatingPill: some View {
        if !mapAvailable || model.pendingReveal != nil {
            EmptyView()
        } else if isScoutingSpot {
            // Minimalistic in-place morphing Liquid Glass loading pill
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color("AppPrimary"))
                Text("Scouting this spot…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("AppPrimaryText"))
                Button {
                    prefetcher.cancelSpot()
                    model.tappedDimCoordinate = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppSecondaryText"))
                        .padding(6)
                }
                .accessibilityLabel("Cancel scouting")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .liquidGlass(in: Capsule())
        } else if let dimCoord = model.tappedDimCoordinate {
            // Self-discoverable tap-in-fog confirmation callout (zero accidental API calls!)
            HStack(spacing: 10) {
                Button {
                    Task { await scoutDimSpot(at: dimCoord) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(Color("AppPrimary"))
                        Text("Find Sidequests here")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color("AppPrimaryText"))
                    }
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)

                Button {
                    model.tappedDimCoordinate = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppSecondaryText"))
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
                    { Task { await scoutDimSpot(at: coord) } }
                },
                onDismiss: { prefetcher.cancelSpot() }
            )
        } else if model.showExploreThisAreaPill && model.camera.perspective == .nearby {
            Button {
                let target = model.currentViewportAreaTarget()
                model.markCurrentViewportExplored()
                areaDeckTarget = target
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "safari.fill")
                        .foregroundStyle(Color("AppPrimary"))
                    Text("Explore this area")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .contentShape(Capsule())
            }
            .liquidGlass(in: Capsule())
            .buttonStyle(PressableButtonStyle())
        } else if model.camera.perspective == .nearby {
            let homeTarget = currentHomeAreaTarget()
            let homeState = prefetcher.state(for: homeTarget.key)
            if case .failed(let msg) = homeState {
                SubtleErrorPill(
                    message: msg,
                    onRetry: {
                        Task {
                            await prefetcher.ensureAreaReady(for: homeTarget, forceRefresh: true, worldStore: worldStore, context: modelContext)
                        }
                    },
                    onDismiss: { prefetcher.dismissAreaError(for: homeTarget.key) }
                )
            } else if let liveErr = prefetcher.liveDropError, worldStore.activeQuests.isEmpty {
                SubtleErrorPill(
                    message: liveErr,
                    onRetry: {
                        Task {
                            await prefetcher.refreshDailyLiveDropIfNeeded(for: homeTarget, worldStore: worldStore, context: modelContext)
                        }
                    },
                    onDismiss: { prefetcher.dismissLiveDropError() }
                )
            } else if worldStore.activeQuests.isEmpty {
                let isWarming: Bool = {
                    if case .loading = homeState { return true }
                    return false
                }()
                Button {
                    selectedTab = .explore
                } label: {
                    HStack(spacing: 8) {
                        if isWarming {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color("AppPrimary"))
                            Text("Finding Sidequests nearby…")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color("AppPrimaryText"))
                        } else {
                            Image(systemName: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color("AppPrimary"))
                            Text(worldStore.completedQuests.isEmpty ? "Tap dark areas or explore nearby" : "Explore Sidequests nearby")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color("AppPrimaryText"))
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color("AppSecondaryText"))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .contentShape(Capsule())
                }
                .liquidGlass(in: Capsule())
                .buttonStyle(PressableButtonStyle())
            }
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
            spotPreviewQuest = nil
            model.tappedDimCoordinate = nil
            prefetcher.cancelSpot()
            if model.selectedPinID != id {
                completionModel.reset()
                model.selectedPinID = id
            }
            if let q = worldStore.quest(withID: id) {
                model.focusPin(at: q.coordinate, reducedMotion: reducedMotion)
            }
        }

        model.onTapCompletedPin = { id in
            dismissFloatingCard()
            if let quest = worldStore.quest(withID: id) {
                onOpenMemory(quest)
            }
        }

        model.onTapDimFog = { coord in
            if floatingCardMode != nil {
                dismissFloatingCard()
                return
            }
            prefetcher.cancelSpot()
            model.tappedDimCoordinate = coord
        }
    }

    private func scoutDimSpot(at coord: CLLocationCoordinate2D) async {
        lastScoutedSpotCoord = coord
        if let spot = await prefetcher.generateSpotSidequest(at: coord, worldStore: worldStore, context: modelContext) {
            model.tappedDimCoordinate = nil
            spotPreviewQuest = spot
            model.focusPin(at: spot.coordinate, reducedMotion: reducedMotion)
        }
    }

    private func pinSpotPreview(_ quest: Quest) {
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
        // Tag offline region codes if missing.
        let needsGeo = quest.countryCode == nil || (quest.countryCode == "US" && quest.admin1Code == nil)
        dismissFloatingCard()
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
        quest.unpin()
        try? modelContext.save()
        worldStore.refresh()
        dismissFloatingCard()
    }

    private func dismissFloatingCard() {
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
