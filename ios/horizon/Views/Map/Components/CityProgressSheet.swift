import SwiftUI

struct CityProgressSheet: View {
    let progress: CityProgress
    let isMetro: Bool
    let onExplore: (CityArea) -> Void
    let onZoomOut: () -> Void
    let onMemory: (Quest) -> Void
    @Environment(WorldStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var area: CityArea { isMetro ? progress.atlas.metro : progress.atlas.city }
    private var score: CityScore { isMetro ? progress.metro : progress.city }
    private var memories: [Quest] {
        let ids = isMetro ? progress.metroIDs : progress.cityIDs
        return store.completedQuests.filter { ids.contains($0.id) }
    }

    private var metroHint: String {
        switch score.cities {
        case 0: "Complete Sidequests in two cities"
        case 1: "Discover one more city"
        default: "\(score.cities) cities discovered"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(score.percentage)% explored").font(.title2.bold())
                        ProgressView(value: Double(score.percentage), total: 100)
                        Text(score.count >= score.target ? "\(score.count) Sidequests completed" : "\(score.count) of \(score.target) Sidequests")
                        if isMetro {
                            Text(metroHint)
                        }
                    }
                    .font(.subheadline)
                    .padding(.vertical, 6)
                    if isMetro {
                        NavigationLink {
                            NearbyCityList(progress: progress, onExplore: onExplore)
                        } label: {
                            Label("Explore Nearby Cities", systemImage: "building.2")
                        }
                    } else {
                        Button("Explore Somewhere New", systemImage: "safari") { onExplore(area) }
                            .foregroundStyle(.primary)
                        if !progress.atlas.neighbors.isEmpty {
                            Button("Zoom out to Metro", systemImage: "minus.magnifyingglass", action: onZoomOut)
                                .foregroundStyle(.primary)
                        }
                    }
                } footer: {
                    if area.estimated { Text("Estimated area around \(area.name).") }
                }

                Section {
                    if memories.isEmpty {
                        Text("Your completed Sidequests will appear here.").foregroundStyle(.secondary)
                    }
                    ForEach(memories, id: \.id) { quest in
                        Button { onMemory(quest) } label: {
                            HStack {
                                if let data = quest.coverThumbnailData, let image = UIImage(data: data) {
                                    Image(uiImage: image).resizable().scaledToFill()
                                        .frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 9))
                                }
                                VStack(alignment: .leading) {
                                    Text(quest.placeDisplayName).font(.headline)
                                    if let date = quest.completedAt {
                                        Text(date, style: .date).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }.foregroundStyle(.primary)
                    }
                } header: {
                    Text("Memories")
                } footer: {
                    Text(progress.atlas.source)
                }
            }
            .navigationTitle(isMetro ? progress.atlas.metroName : area.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.tint(.primary) } }
        }
    }
}


private struct NearbyCityList: View {
    let progress: CityProgress
    let onExplore: (CityArea) -> Void
    @State private var search = ""

    private var cities: [CityArea] {
        progress.atlas.neighbors.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List(cities) { city in
            Button { onExplore(city) } label: {
                HStack {
                    Text(city.name)
                    Spacer()
                    let count = progress.counts[city.id, default: 0]
                    Text(count == 0 ? "Explore" : "\(min(100, count * 100 / city.target))%")
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption)
                }
            }.foregroundStyle(.primary)
        }
        .overlay {
            if cities.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .navigationTitle("Nearby Cities")
        .searchable(text: $search, prompt: "Find a city")
    }
}
