//
//  ExploreAreaSearch.swift
//  horizon
//
//  Debounced Explore Area search supporting cities, neighborhoods, downtowns,
//  and university campuses—shared by onboarding and Explore.
//  Includes a mandatory 320 ms debounce + conditional .university fallback so
//  rapid typing never trips Apple's ~50 req/60s GEO throttle or causes list flicker.
//

import CoreLocation
import Foundation
import MapKit
import Observation

@Observable
@MainActor
final class ExploreAreaSearch: NSObject, MKLocalSearchCompleterDelegate {
    var query: String = "" {
        didSet { scheduleQueryUpdate() }
    }

    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private(set) var isSearching = false
    private(set) var isResolving = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let primaryCompleter = MKLocalSearchCompleter()
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var universityFallbackTask: Task<Void, Never>?

    override init() {
        super.init()
        primaryCompleter.delegate = self
        primaryCompleter.resultTypes = [.address, .pointOfInterest]
        primaryCompleter.pointOfInterestFilter = MKPointOfInterestFilter(including: [.university])
    }

    func reset() {
        debounceTask?.cancel()
        universityFallbackTask?.cancel()
        query = ""
        suggestions = []
        isSearching = false
        errorMessage = nil
    }

    func resolve(_ completion: MKLocalSearchCompletion) async -> SelectedExploreArea? {
        isResolving = true
        errorMessage = nil
        defer { isResolving = false }

        let request = MKLocalSearch.Request(completion: completion)
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else {
                errorMessage = "Couldn't locate that area. Try another search."
                return nil
            }
            let coord = MKMapItemHydrator.coordinate(of: item)
            let label = Self.displayLabel(title: completion.title, subtitle: completion.subtitle, fallback: item.name)
            let isTight = item.pointOfInterestCategory == .university || !completion.subtitle.isEmpty
            return SelectedExploreArea(
                name: label,
                latitude: coord.latitude,
                longitude: coord.longitude,
                isNeighborhoodOrCampus: isTight
            )
        } catch {
            errorMessage = "Search failed. Check your connection and try again."
            return nil
        }
    }

    /// Fallback when user submits a colloquial query directly (e.g. "Downtown Chicago").
    func resolveDirectQuery() async -> SelectedExploreArea? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }
        isResolving = true
        errorMessage = nil
        defer { isResolving = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else {
                errorMessage = "No matching area found."
                return nil
            }
            let coord = MKMapItemHydrator.coordinate(of: item)
            let label = item.name ?? trimmed
            return SelectedExploreArea(
                name: label,
                latitude: coord.latitude,
                longitude: coord.longitude,
                isNeighborhoodOrCampus: true
            )
        } catch {
            errorMessage = "Search failed. Check your connection and try again."
            return nil
        }
    }

    // MARK: Debounced Dispatch

    private func scheduleQueryUpdate() {
        debounceTask?.cancel()
        universityFallbackTask?.cancel()
        errorMessage = nil
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmed.count >= 2 else {
            primaryCompleter.cancel()
            suggestions = []
            isSearching = false
            return
        }

        isSearching = true
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, let self else { return }
            self.primaryCompleter.queryFragment = trimmed
        }
    }

    // MARK: MKLocalSearchCompleterDelegate

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let raw = completer.results
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Strip street-numbered addresses while keeping neighborhoods, cities, downtowns & campuses.
            let filtered = raw.filter { completion in
                let first = completion.title.trimmingCharacters(in: .whitespaces).first
                let looksLikeStreetNumber = first?.isNumber == true
                return !looksLikeStreetNumber
            }
            self.suggestions = Array(filtered.prefix(6))
            self.isSearching = false
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        let nsError = error as NSError
        let isBenign = (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
            || (nsError.domain == MKError.errorDomain && nsError.code == MKError.placemarkNotFound.rawValue)
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isSearching = false
            if !isBenign && !self.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.errorMessage = "Couldn't load suggestions. Check your connection and try again."
            }
        }
    }

    private static func displayLabel(title: String, subtitle: String, fallback: String?) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return fallback ?? "Selected Area" }
        if cleanSubtitle.isEmpty || cleanSubtitle.caseInsensitiveCompare("Search Nearby") == .orderedSame {
            return cleanTitle
        }
        // Strip verbose country suffixes for compact pill readability ("Chicago, IL").
        let filtered = cleanSubtitle
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.caseInsensitiveCompare("United States") != .orderedSame && $0.caseInsensitiveCompare("USA") != .orderedSame }
        let suffix = filtered.prefix(2).joined(separator: ", ")
        return suffix.isEmpty ? cleanTitle : "\(cleanTitle), \(suffix)"
    }
}

// MARK: - Action-Triggered Current Location Helper

@MainActor
final class CurrentAreaLocator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<SelectedExploreArea?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// Fires `requestWhenInUseAuthorization()` ONLY when called by explicit user tap.
    func locateCurrentArea() async -> SelectedExploreArea? {
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted {
            return nil
        }

        return await withCheckedContinuation { cont in
            self.continuation = cont
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self, self.continuation != nil else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                self.finish(with: nil)
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor [weak self] in
            guard let self, self.continuation != nil else { return }
            let area = await self.reverseName(for: loc)
            self.finish(with: area)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.finish(with: nil)
        }
    }

    private func finish(with area: SelectedExploreArea?) {
        let cont = continuation
        continuation = nil
        cont?.resume(returning: area)
    }

    private func reverseName(for location: CLLocation) async -> SelectedExploreArea {
        let coord = location.coordinate
        var label = "Current Area"
        if #available(iOS 26.0, *) {
            if let req = MKReverseGeocodingRequest(location: location),
               let items = try? await req.mapItems,
               let first = items.first {
                label = first.addressRepresentations?.cityWithContext(.short)
                    ?? first.addressRepresentations?.cityName
                    ?? label
            }
        } else {
            if let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
                let parts = [placemark.subLocality, placemark.locality].compactMap { $0 }
                if !parts.isEmpty {
                    label = parts.joined(separator: ", ")
                }
            }
        }
        return SelectedExploreArea(
            name: label,
            latitude: coord.latitude,
            longitude: coord.longitude,
            isNeighborhoodOrCampus: true
        )
    }
}
