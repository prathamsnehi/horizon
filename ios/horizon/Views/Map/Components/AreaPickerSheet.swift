//
//  AreaPickerSheet.swift
//  horizon
//
//  Clean Explore Area search sheet (cities, neighborhoods, downtowns, campuses)
//  plus one-tap "Use my current area" via action-triggered CLLocationManager.
//

import MapKit
import SwiftUI

struct AreaPickerSheet: View {
    let currentAreaName: String
    let onSelect: (SelectedExploreArea) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ExploreAreaSearch()
    @State private var locator = CurrentAreaLocator()
    @State private var isLocating = false
    @State private var locationDeniedHint = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()

                VStack(alignment: .leading, spacing: 16) {
                    Button {
                        Task { await useCurrentLocation() }
                    } label: {
                        HStack(spacing: 10) {
                            if isLocating {
                                ProgressView()
                                    .tint(Color("AppPrimary"))
                            } else {
                                Image(systemName: "location.fill")
                                    .foregroundStyle(Color("AppPrimary"))
                            }
                            Text(isLocating ? "Finding your area…" : "Use my current area")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color("AppPrimaryText"))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color("AppSecondaryText"))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .disabled(isLocating || search.isResolving)

                    if locationDeniedHint {
                        Text("Location access is off — search any neighborhood, campus, or city below.")
                            .font(.caption)
                            .foregroundStyle(Color("AppSecondaryText"))
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Color("AppSecondaryText"))
                        TextField("Neighborhood, campus, or city", text: $search.query)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .focused($searchFocused)
                            .onSubmit {
                                Task {
                                    if let area = await search.resolveDirectQuery() {
                                        onSelect(area)
                                        dismiss()
                                    }
                                }
                            }
                        if !search.query.isEmpty {
                            Button {
                                search.reset()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(Color("AppSecondaryText"))
                            }
                            .accessibilityLabel("Clear search")
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if let error = search.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if search.isResolving {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Loading area…")
                                .font(.footnote)
                                .foregroundStyle(Color("AppSecondaryText"))
                        }
                        .padding(.top, 8)
                    } else if !search.suggestions.isEmpty {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                ForEach(search.suggestions, id: \.self) { suggestion in
                                    Button {
                                        Task {
                                            if let area = await search.resolve(suggestion) {
                                                onSelect(area)
                                                dismiss()
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "mappin.circle.fill")
                                                .foregroundStyle(Color("AppPrimary"))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(suggestion.title)
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundStyle(Color("AppPrimaryText"))
                                                    .lineLimit(1)
                                                if !suggestion.subtitle.isEmpty {
                                                    Text(suggestion.subtitle)
                                                        .font(.caption)
                                                        .foregroundStyle(Color("AppSecondaryText"))
                                                        .lineLimit(1)
                                                }
                                            }
                                            Spacer()
                                        }
                                        .padding(.vertical, 12)
                                        .padding(.horizontal, 14)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if suggestion != search.suggestions.last {
                                        Divider().padding(.leading, 44)
                                    }
                                }
                            }
                            .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    } else if search.query.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Currently exploring \(currentAreaName)")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Color("AppPrimaryText"))
                            Text("Jump to downtown, your campus, another state, or anywhere in the world.")
                                .font(.caption)
                                .foregroundStyle(Color("AppSecondaryText"))
                        }
                        .padding(.top, 6)
                    }

                    Spacer(minLength: 0)
                }
                .padding(20)
            }
            .navigationTitle("Explore Area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(Color("AppPrimary"))
                }
            }
        }
    }

    private func useCurrentLocation() async {
        isLocating = true
        locationDeniedHint = false
        defer { isLocating = false }

        if let area = await locator.locateCurrentArea() {
            onSelect(area)
            dismiss()
        } else {
            locationDeniedHint = true
            searchFocused = true
        }
    }
}
