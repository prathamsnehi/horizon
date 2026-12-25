//
//  ExploreAreaStep.swift
//  horizon
//
//  Screen 4 — Starting Explore Area.
//  Action-triggered "Use my current area" plus debounced neighborhood /
//  downtown / campus / city search.
//

import MapKit
import SwiftUI

struct ExploreAreaStep: View {
    @Bindable var model: OnboardingFlowScreenModel
    let onBack: () -> Void
    let onStartExploring: () -> Void

    @State private var search = ExploreAreaSearch()
    @State private var locator = CurrentAreaLocator()
    @State private var isLocating = false
    @State private var locationError: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(width: 38, height: 38)
                        .background(Color("AppSurface"), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Back")

                OnboardingProgressBar(currentStep: 3)

                Color.clear.frame(width: 38, height: 38)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Where do you want to start?")
                            .font(.title.weight(.bold))
                            .foregroundStyle(Color("AppPrimaryText"))
                        Text("Pick downtown, your campus, or any neighborhood — switch freely anytime.")
                            .font(.subheadline)
                            .foregroundStyle(Color("AppSecondaryText"))
                    }

                    currentLocationButton

                    if let locationError {
                        SubtleInlineError(message: locationError)
                    }

                    searchBar

                    if let selected = model.selectedArea {
                        selectedAreaBanner(selected)
                    }

                    if !search.suggestions.isEmpty {
                        suggestionsList
                    }

                    if let searchError = search.errorMessage {
                        SubtleInlineError(message: searchError)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)

            Button(action: onStartExploring) {
                HStack(spacing: 8) {
                    Image(systemName: "map.fill")
                    Text("Start Exploring")
                }
                .primaryCapsule(isEnabled: model.canStartExploring)
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(!model.canStartExploring)
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
    }

    private var currentLocationButton: some View {
        Button {
            Task {
                isLocating = true
                locationError = nil
                if let area = await locator.locateCurrentArea() {
                    model.selectedArea = area
                    search.reset()
                } else {
                    locationError = "Location wasn't available. Try searching for your neighborhood below."
                }
                isLocating = false
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color("AppPrimary").opacity(0.14))
                        .frame(width: 38, height: 38)
                    if isLocating {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Color("AppPrimary"))
                    } else {
                        Image(systemName: "location.fill")
                            .foregroundStyle(Color("AppPrimary"))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use my current area")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                    Text("Detects your neighborhood right now")
                        .font(.caption)
                        .foregroundStyle(Color("AppSecondaryText"))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color("AppSecondaryText"))
            }
            .padding(14)
            .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color("AppSecondaryText").opacity(0.16), lineWidth: 0.5)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(isLocating)
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color("AppSecondaryText"))
            TextField("Search neighborhood, campus, or city…", text: $search.query)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    Task {
                        if let resolved = await search.resolveDirectQuery() {
                            model.selectedArea = resolved
                            search.reset()
                        }
                    }
                }
                .font(.subheadline)
            if search.isSearching || search.isResolving {
                ProgressView()
                    .controlSize(.small)
            } else if !search.query.isEmpty {
                Button {
                    search.reset()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color("AppSecondaryText"))
                }
            }
        }
        .padding(14)
        .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color("AppSecondaryText").opacity(0.16), lineWidth: 0.5)
        )
    }

    private func selectedAreaBanner(_ selected: SelectedExploreArea) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color("AppPrimary"))
            Text(selected.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("AppPrimaryText"))
                .lineLimit(1)
            Spacer()
            Button("Clear") {
                model.selectedArea = nil
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color("AppSecondaryText"))
        }
        .padding(14)
        .background(Color("AppPrimary").opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var suggestionsList: some View {
        VStack(spacing: 0) {
            ForEach(Array(search.suggestions.enumerated()), id: \.offset) { index, item in
                Button {
                    Task {
                        if let resolved = await search.resolve(item) {
                            model.selectedArea = resolved
                            search.reset()
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(Color("AppPrimary"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Color("AppPrimaryText"))
                                .lineLimit(1)
                            if !item.subtitle.isEmpty {
                                Text(item.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(Color("AppSecondaryText"))
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                }
                .buttonStyle(.plain)

                if index < search.suggestions.count - 1 {
                    Divider().padding(.leading, 40)
                }
            }
        }
        .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color("AppSecondaryText").opacity(0.16), lineWidth: 0.5)
        )
    }
}
