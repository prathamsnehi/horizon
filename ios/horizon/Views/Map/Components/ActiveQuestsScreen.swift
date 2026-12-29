import CoreLocation
import SwiftData
import SwiftUI
import UIKit

struct ActiveQuestsScreen: View {
    let model: MapScreenModel
    let onSelect: (Quest) -> Void
    let onExplore: () -> Void

    @Environment(WorldStore.self) private var worldStore
    @State private var search = ""

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let drops = entries(worldStore.liveDrops)
            let pinned = entries(worldStore.activeQuests)

            if drops.isEmpty && pinned.isEmpty {
                if search.isEmpty {
                    ContentUnavailableView {
                        Label("No quests yet", systemImage: "bookmark")
                    } description: {
                        Text("Pin a Sidequest in Explore to save it here.")
                    } actions: {
                        Button("Find Sidequests", action: onExplore)
                            .buttonStyle(.borderedProminent)
                            .tint(Color("AppPrimary"))
                            .foregroundStyle(Color("AppOnPrimary"))
                    }
                } else {
                    ContentUnavailableView.search(text: search)
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if model.userLocation == nil { locationAction }
                        if !drops.isEmpty {
                            section("Live Drops", icon: "bolt.fill", entries: drops)
                        }
                        if !pinned.isEmpty {
                            section("Pinned", icon: "bookmark.fill", entries: pinned)
                                .padding(.top, drops.isEmpty ? 0 : 8)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background(Color("AppBackground").ignoresSafeArea())
        .navigationTitle("Active Quests")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .searchable(text: $search, prompt: "Search quests or places")
        .tint(.primary)
    }

    @ViewBuilder
    private var locationAction: some View {
        switch model.locationAuthorization {
        case .notDetermined:
            Button("Use my location for distances", systemImage: "location.fill") {
                model.requestLocationAccess()
            }
            .buttonStyle(.bordered)
        case .denied:
            if let settings = URL(string: UIApplication.openSettingsURLString) {
                Link(destination: settings) {
                    Label("Enable distances in Settings", systemImage: "location.slash")
                }
                .buttonStyle(.bordered)
            }
        case .restricted:
            Label("Location unavailable", systemImage: "location.slash")
                .foregroundStyle(.secondary)
        default:
            Label("Finding your location…", systemImage: "location")
                .foregroundStyle(.secondary)
        }
    }

    private func entries(_ quests: [Quest]) -> [ActiveQuestEntry] {
        let origin = model.userLocation.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let entries = quests.compactMap { quest -> ActiveQuestEntry? in
            guard !quest.isExpired, query.isEmpty || quest.title.localizedStandardContains(query)
                || quest.placeDisplayName.localizedStandardContains(query)
                || quest.locality?.localizedStandardContains(query) == true else { return nil }
            let distance = origin?.distance(from: CLLocation(latitude: quest.latitude, longitude: quest.longitude))
            return ActiveQuestEntry(quest: quest, distance: distance, countdown: quest.liveCountdownText)
        }
        guard origin != nil else { return entries }
        return entries.sorted { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
    }

    private func section(_ title: LocalizedStringKey, icon: String, entries: [ActiveQuestEntry]) -> some View {
        Section {
            ForEach(entries, id: \.quest.id) { entry in
                Button {
                    guard !entry.quest.isExpired else { return }
                    onSelect(entry.quest)
                } label: {
                    ActiveQuestCard(entry: entry)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens quest details on the map")
            }
        } header: {
            HStack(spacing: 8) {
                Label(title, systemImage: icon)
                    .font(.title3.bold())
                Text(entries.count, format: .number)
                    .font(.subheadline.bold().monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                if model.userLocation != nil && entries.count > 1 {
                    Text("Nearest first")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

private struct ActiveQuestEntry {
    let quest: Quest
    let distance: CLLocationDistance?
    let countdown: String?
}

private struct ActiveQuestCard: View {
    let entry: ActiveQuestEntry
    private var quest: Quest { entry.quest }

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var image: UIImage?

    var body: some View {
        Group {
            if quest.isLiveDrop {
                liveCard
            } else {
                pinnedCard
            }
        }
        .multilineTextAlignment(.leading)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(Rectangle())
        .shadow(color: .black.opacity(0.06), radius: 6, y: 3)
        .accessibilityElement(children: .combine)
        .task(id: quest.id) {
            let service = PlaceSnapshotService.shared
            let key = quest.id.uuidString
            image = service.cachedLookAround(key: key)?.image ?? service.cachedSatelliteHero(questID: quest.id)
            if image == nil {
                image = await service.satelliteHero(
                    questID: quest.id, coordinate: quest.coordinate, unlockRadiusMeters: quest.unlockRadiusMeters
                )
            }
            guard !Task.isCancelled else { return }
            let wide = quest.isLiveDrop || typeSize.isAccessibilitySize
            if let street = await service.lookAroundBadge(
                key: key, mapItemIdentifier: quest.mkMapItemIdentifier,
                coordinate: quest.coordinate, placeName: quest.placeDisplayName,
                size: wide ? CGSize(width: 390, height: 240) : CGSize(width: 160, height: 128)
            ), !Task.isCancelled {
                image = street.image
            }
        }
    }

    private var liveCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(entry.countdown ?? "Live Drop", systemImage: "bolt.fill")
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(Color("AppOnPrimary"))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color("AppPrimary"), in: Capsule())
            Spacer(minLength: 44)
            titleAndPlace
            metadata
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 216, alignment: .leading)
        .foregroundStyle(.white)
        .background {
            artwork.overlay {
                LinearGradient(colors: [.black.opacity(0.08), .black.opacity(0.55), .black.opacity(0.88)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    private var pinnedCard: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                             : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            artwork
                .frame(width: stacked ? nil : 102, height: stacked ? 155 : 120)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(quest.boldnessTier.displayName)
                        .font(.caption.bold())
                        .foregroundStyle(Color("AppOnPrimary"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color("AppPrimary"), in: RoundedRectangle(cornerRadius: 6))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                titleAndPlace
                metadata
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
        .padding(10)
        .background(Color("AppSurface"))
    }

    private var artwork: some View {
        Color(red: 0.12, green: 0.15, blue: 0.2)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "map.fill").font(.title).foregroundStyle(Color("AppPrimary"))
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    private var titleAndPlace: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(quest.title)
                .font(quest.isLiveDrop ? .title2.bold() : .headline)
            Text(placeLabel)
                .font(.subheadline)
                .opacity(0.8)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var placeLabel: String {
        let name = quest.placeDisplayName
        guard let city = quest.locality, !city.isEmpty, !name.localizedStandardContains(city) else { return name }
        return "\(name) · \(city)"
    }

    private var metadata: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { stats }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 5) { stats }
        }
        .font(.footnote.weight(.semibold))
    }

    @ViewBuilder
    private var stats: some View {
        if let distance = entry.distance {
            let value = Measurement(value: distance, unit: UnitLength.meters)
            Label(value.formatted(.measurement(width: .abbreviated, usage: .road)), systemImage: "location.fill")
        }
        Label(quest.formattedActivityTime, systemImage: "clock")
    }
}

#Preview("Active Quests") {
    NavigationStack {
        ActiveQuestsScreen(model: MapScreenModel(), onSelect: { _ in }, onExplore: {})
    }
    .environment(PreviewSwiftData.worldStore)
    .modelContainer(PreviewSwiftData.container)
}
