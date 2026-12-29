import MapKit
import SwiftUI

struct AreaPickerSheet: View {
    let currentAreaName: String
    let onSelect: (SelectedExploreArea) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AreaSearchList(currentAreaName: currentAreaName) { area in
                onSelect(area)
                dismiss()
            }
            .navigationTitle("Explore Area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(.primary)
    }
}

struct AreaSearchList: View {
    var currentAreaName: String?
    let onSelect: (SelectedExploreArea) -> Void

    @State private var search = ExploreAreaSearch()
    @State private var locator = CurrentAreaLocator()
    @State private var isLocating = false
    @State private var locationDenied = false
    @State private var destination: CityAtlas?
    @State private var resolvingDestination = false
    @State private var selectionTask: Task<Void, Never>?

    var body: some View {
        List {
            if search.query.isEmpty {
                Section {
                    Button("Find My City", systemImage: "location.fill") {
                        selectionTask = Task {
                            isLocating = true
                            defer { isLocating = false }
                            let result = await locator.locateCurrentArea()
                            guard !Task.isCancelled else { return }
                            if let result { await chooseDestination(result) } else { locationDenied = true }
                        }
                    }
                    if let currentAreaName {
                        LabeledContent("For You", value: currentAreaName)
                    }
                } footer: {
                    if locationDenied {
                        Text("Location is unavailable. Search for a city instead.")
                    } else if currentAreaName == nil {
                        Text("Choose a city or its wider metro for For You. You can change it anytime in Explore.")
                    }
                }
            }
            if isLocating || search.isResolving || resolvingDestination {
                ProgressView(isLocating ? "Finding your area…" : "Opening area…")
            } else {
                ForEach(search.suggestions, id: \.self) { suggestion in
                    Button {
                        selectionTask = Task {
                            if let area = await search.resolve(suggestion), !Task.isCancelled { await chooseDestination(area) }
                        }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(suggestion.title)
                            if !suggestion.subtitle.isEmpty {
                                Text(suggestion.subtitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if let error = search.errorMessage {
                    SubtleInlineError(message: error)
                } else if search.isSearching {
                    ProgressView("Searching…")
                } else if search.query.count >= 2 && search.suggestions.isEmpty {
                    Button("Search for “\(search.query)”", action: submit)
                }
            }
        }
        .disabled(isLocating || search.isResolving || resolvingDestination)
        .confirmationDialog("Explore the city or the whole metro?", isPresented: Binding(
            get: { destination != nil },
            set: { if !$0 { destination = nil } }
        ), titleVisibility: .visible, presenting: destination) { atlas in
            Button(atlas.city.name) { select(atlas, metro: false) }
            if !atlas.neighbors.isEmpty {
                Button(atlas.metroName) { select(atlas, metro: true) }
            }
        }
        .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search for a city")
        .onSubmit(of: .search, submit)
        .onDisappear { selectionTask?.cancel() }
    }

    private func chooseDestination(_ area: SelectedExploreArea) async {
        resolvingDestination = true
        defer { resolvingDestination = false }
        let point = CLLocationCoordinate2D(latitude: area.latitude, longitude: area.longitude)
        let atlas = await CityAtlasService.shared.destination(at: point, name: area.name)
        guard !Task.isCancelled else { return }
        destination = atlas
    }

    private func select(_ atlas: CityAtlas, metro: Bool) {
        let point = atlas.city.center
        onSelect(SelectedExploreArea(name: metro ? atlas.metroName : atlas.city.name,
                                     latitude: point.latitude, longitude: point.longitude, includesMetro: metro))
    }

    private func submit() {
        guard !isLocating, !search.isResolving, !resolvingDestination else { return }
        selectionTask = Task {
            if let area = await search.resolveDirectQuery(), !Task.isCancelled { await chooseDestination(area) }
        }
    }
}
