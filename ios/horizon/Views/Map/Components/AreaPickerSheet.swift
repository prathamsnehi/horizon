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
    @State private var selectionTask: Task<Void, Never>?

    var body: some View {
        List {
            if search.query.isEmpty {
                Section {
                    Button("Use Current Location", systemImage: "location.fill") {
                        selectionTask = Task {
                            isLocating = true
                            defer { isLocating = false }
                            let result = await locator.locateCurrentArea()
                            guard !Task.isCancelled else { return }
                            if let result { onSelect(result) } else { locationDenied = true }
                        }
                    }
                    if let currentAreaName {
                        LabeledContent("Current area", value: currentAreaName)
                    }
                } footer: {
                    if locationDenied {
                        Text("Location is unavailable. Search for a city or neighborhood instead.")
                    } else if currentAreaName == nil {
                        Text("Pick an area for your first Sidequests. Change it anytime in Explore.")
                    }
                }
            }
            if isLocating || search.isResolving {
                ProgressView(isLocating ? "Finding your area…" : "Opening area…")
            } else {
                ForEach(search.suggestions, id: \.self) { suggestion in
                    Button {
                        selectionTask = Task {
                            if let area = await search.resolve(suggestion), !Task.isCancelled { onSelect(area) }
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
        .disabled(isLocating || search.isResolving)
        .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "City, neighborhood, or campus")
        .onSubmit(of: .search, submit)
        .onDisappear { selectionTask?.cancel() }
    }

    private func submit() {
        guard !isLocating, !search.isResolving else { return }
        selectionTask = Task {
            if let area = await search.resolveDirectQuery(), !Task.isCancelled { onSelect(area) }
        }
    }
}
