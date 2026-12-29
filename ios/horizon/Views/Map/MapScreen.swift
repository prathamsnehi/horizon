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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    private enum Panel {
        case list
        case progress(metro: Bool)
        case detail(Quest, preview: Bool)
        case area(AreaTarget)
    }

    @State private var visible = false
    @State private var panel: Panel?
    @State private var detent = PresentationDetent.medium
    @State private var pendingMemory: Quest?
    @State private var dismissingCompletion = false
    @State private var lastScoutedSpotCoord: CLLocationCoordinate2D?

    private var selection: [Double] {
        let anchor = worldStore.profile?.exploreCoordinate ?? model.activeAreaCoordinate
        return [anchor.latitude, anchor.longitude]
    }

    private var mapAvailable: Bool { model.camera.failure == nil }

    private var revealPocket: FogPocketSnapshot? {
        visible && selectedTab == .map && !dismissingCompletion ? model.pendingReveal : nil
    }

    private var isExploringSpot: Bool {
        if case .loading = prefetcher.spotLoadState { return true }
        return false
    }

    var body: some View {
        ZStack {
            // Keep keyboard insets out of the satellite camera.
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

            VStack {
                if mapAvailable {
                    MapControls(model: model, worldStore: worldStore)
                }
                Spacer()
                if panel == nil {
                    bottomFloatingPill
                        .environment(\.colorScheme, .dark)
                        .padding(.bottom, 20)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Color("AppBackground").ignoresSafeArea())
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
            } else {
                prefetcher.cancelSpot()
                model.tappedDimCoordinate = nil
            }
        }
        .onChange(of: selection) {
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
        .task(id: selection) {
            let point = CLLocationCoordinate2D(latitude: selection[0], longitude: selection[1])
            let tags = await WorldAtlas.shared.tagOffline(coordinate: point)
            guard !Task.isCancelled else { return }
            let atlas = await CityAtlasService.shared.resolve(point, name: model.activeAreaName, country: tags.countryCode)
            guard !Task.isCancelled else { return }
            let awaitingFrame = model.awaitingCityFrame
            model.camera.progress = CityProgress(atlas: atlas, pins: worldStore.completedPins.map { ($0.id, $0.coordinate) })
            if awaitingFrame && model.camera.perspective.isUrban {
                model.navigate(.city, pockets: [], activePins: [], reducedMotion: reducedMotion)
            }
        }
        .onChange(of: worldStore.completedPins) {
            if let atlas = model.camera.progress?.atlas {
                model.camera.progress = CityProgress(atlas: atlas, pins: worldStore.completedPins.map { ($0.id, $0.coordinate) })
            }
        }
        .onChange(of: model.camera.perspective) {
            model.tappedDimCoordinate = nil
            prefetcher.cancelSpot()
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
        .sheet(isPresented: Binding(
            get: { panel != nil },
            set: { if !$0 { panel = nil } }
        ), onDismiss: finishDismissal) {
            switch panel {
            case .progress(let metro):
                if let progress = model.camera.progress {
                    CityProgressSheet(progress: progress, isMetro: metro, onExplore: exploreCity, onZoomOut: {
                        panel = nil
                        model.navigate(.metro, pockets: [], activePins: [], reducedMotion: reducedMotion)
                    }, onMemory: { quest in
                        pendingMemory = quest
                        panel = nil
                    })
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            case .area(let target):
                ExploreAreaDeckSheet(target: target) { focusAndOpen($0) }
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            case .list:
                ActiveQuestsList(onSelect: { focusAndOpen($0) })
                    .presentationDetents([.medium, .large], selection: $detent)
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .presentationDragIndicator(.visible)
            case .detail(let quest, let preview):
                QuestDetailSheet(
                    quest: quest,
                    preview: preview,
                    detent: $detent,
                    onPin: { pinSpotPreview(quest, open: $0) },
                    onComplete: { completeSidequest(quest) },
                    onRemove: { removeFromMap(quest) }
                )
                .id(quest.id)
                .presentationDetents([.medium, .large], selection: $detent)
                .presentationDragIndicator(.visible)
            case nil:
                EmptyView()
            }
        }
    }

    private func finishDismissal() {
        model.selectedPinID = nil
        if dismissingCompletion {
            dismissingCompletion = false
            worldStore.refresh()
        }
        if let pendingMemory {
            self.pendingMemory = nil
            onOpenMemory(pendingMemory)
        }
    }

    // MARK: Map actions

    @ViewBuilder
    private var bottomFloatingPill: some View {
        if !mapAvailable || model.pendingReveal != nil {
            EmptyView()
        } else if isExploringSpot {
            HStack {
                ProgressView("Exploring…")
                Button("Cancel") { prefetcher.cancelSpot() }.mapButton()
            }
            .padding(10)
            .background(.regularMaterial, in: Capsule())
        } else if let dimCoord = model.tappedDimCoordinate {
            HStack {
                Button("Explore this spot", systemImage: "sparkles") {
                    Task { await exploreDimSpot(at: dimCoord) }
                }
                .mapButton()
                Button("Dismiss", systemImage: "xmark") { model.tappedDimCoordinate = nil }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .mapButton()
            }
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
        } else if model.camera.perspective.isUrban {
            if let progress = model.camera.progress {
                let metro = model.camera.perspective == .metro
                let area = metro ? progress.atlas.metro : progress.atlas.city
                let score = metro ? progress.metro : progress.city
                Button { panel = .progress(metro: metro) } label: {
                    HStack {
                        Text(metro ? progress.atlas.metroName : area.name).lineLimit(1)
                        Text("\(score.percentage)%").monospacedDigit().bold()
                        Image(systemName: "chevron.up").font(.caption.bold())
                    }
                }.mapButton()
            } else {
                ProgressView("Finding city…").padding().background(.regularMaterial, in: Capsule())
            }
        } else if model.camera.perspective == .local {
            nearbyBottomDock
        }
    }

    @ViewBuilder
    private var nearbyBottomDock: some View {
        let pinned = worldStore.activeQuests
        let live = worldStore.liveDrops
        let first = pinned.isEmpty && worldStore.completedQuests.isEmpty

        VStack(spacing: 10) {
            if let message = prefetcher.liveDropError, pinned.isEmpty, live.isEmpty, !model.showExploreThisAreaPill {
                SubtleErrorPill(message: message, onRetry: {
                    let area = AreaTarget(name: model.activeAreaName,
                                          latitude: model.activeAreaCoordinate.latitude,
                                          longitude: model.activeAreaCoordinate.longitude,
                                          searchRadiusMeters: worldStore.profile?.defaultMobilityRadiusMeters ?? 6_000)
                    Task {
                        await prefetcher.refreshDailyLiveDropIfNeeded(for: area, worldStore: worldStore, context: modelContext)
                    }
                }, onDismiss: prefetcher.dismissLiveDropError)
            }
            if model.showExploreThisAreaPill {
                Button {
                    let target = model.currentViewportAreaTarget()
                    model.markCurrentViewportExplored()
                    panel = .area(target)
                } label: {
                    Label(model.pannedAreaName.map { "Explore \($0)" } ?? "Explore this area",
                          systemImage: "safari")
                }
                .mapButton()
            } else if first {
                Button("Find your first Sidequest", systemImage: "safari") {
                    selectedTab = .explore
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color("AppOnPrimary"))
                .controlSize(.large)
            }

            if let only = (pinned.first ?? live.first), pinned.count + live.count == 1 {
                Button {
                    focusAndOpen(only)
                } label: {
                    Label(only.isLiveDrop ? "Live Drop · \(only.placeDisplayName)" : only.placeDisplayName,
                          systemImage: only.isLiveDrop ? "bolt.fill" : "flag.fill")
                        .lineLimit(1)
                }
                .mapButton()
            } else if !pinned.isEmpty || !live.isEmpty {
                Button("On Your Map (\(pinned.count + live.count))", systemImage: "flag.fill") {
                    detent = dynamicTypeSize >= .xxLarge ? .large : .medium
                    panel = .list
                }
                .mapButton()
            } else if !first && !model.showExploreThisAreaPill {
                Button("Find Sidequests", systemImage: "safari") { selectedTab = .explore }
                    .mapButton()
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
            guard model.selectedPinID != id, let quest = worldStore.quest(withID: id) else { return }
            focusAndOpen(quest)
        }
        model.onTapCompletedPin = { id in
            guard let quest = worldStore.quest(withID: id) else { return }
            prefetcher.cancelSpot()
            model.tappedDimCoordinate = nil
            if panel != nil {
                pendingMemory = quest
                panel = nil
            } else {
                onOpenMemory(quest)
            }
        }
        model.onTapCity = { area in
            if area == model.camera.progress?.atlas.city {
                panel = .progress(metro: false)
            } else {
                exploreCity(area)
            }
        }
        model.onTapDimFog = { coord in
            if panel != nil {
                panel = nil
                return
            }
            prefetcher.cancelSpot()
            model.tappedDimCoordinate = coord
        }
    }

    private func exploreCity(_ area: CityArea) {
        let origin = area == model.camera.progress?.atlas.city ? model.activeAreaCoordinate : area.center
        panel = .area(AreaTarget(name: area.name, latitude: origin.latitude, longitude: origin.longitude,
                                 searchRadiusMeters: area.discoveryRadius, city: area,
                                 preferredTravel: worldStore.profile?.defaultMobilityRadiusMeters))
    }

    private func focusAndOpen(_ quest: Quest, preview: Bool = false) {
        prefetcher.cancelSpot()
        model.tappedDimCoordinate = nil
        model.selectedPinID = preview ? nil : quest.id
        detent = dynamicTypeSize >= .xxLarge ? .large : .medium
        panel = .detail(quest, preview: preview)
        model.focusPin(at: quest.coordinate, offsetForCard: true, reducedMotion: reducedMotion)
    }

    private func consumeExploreFocusIfNeeded() {
        guard let id = model.consumePendingFocusQuestID(),
              let quest = worldStore.quest(withID: id), quest.status == .active else { return }
        focusAndOpen(quest)
    }

    private func exploreDimSpot(at coord: CLLocationCoordinate2D) async {
        lastScoutedSpotCoord = coord
        model.tappedDimCoordinate = nil
        if let spot = await prefetcher.generateSpotSidequest(at: coord, worldStore: worldStore, context: modelContext),
           selectedTab == .map, panel == nil {
            focusAndOpen(spot, preview: true)
        }
    }

    private func pinSpotPreview(_ quest: Quest, open: Bool) -> Bool {
        quest.pinToMap()
        do {
            try modelContext.save()
        } catch {
            quest.unpin()
            return false
        }
        worldStore.refresh()
        if open {
            focusAndOpen(quest)
        } else {
            panel = nil
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        return true
    }

    private func completeSidequest(_ quest: Quest) {
        // SwiftData can refresh WorldStore while the sheet is still sliding away.
        dismissingCompletion = true
        model.queueReveal(for: quest)
        panel = nil
        if quest.countryCode == nil || (quest.countryCode == "US" && quest.admin1Code == nil) {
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
        panel = nil
    }
}
