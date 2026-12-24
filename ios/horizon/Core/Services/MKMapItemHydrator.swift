//
//  MKMapItemHydrator.swift
//  horizon
//
//  In-memory-only single-item MKMapItemRequest hydrator for Apple's native
//  .mapItemDetailSheet. Strictly Attachment 6 compliant: never writes Apple
//  MapKit payloads to disk and never batch-hydrates on launch/scroll.
//

import CoreLocation
import Foundation
import MapKit

@MainActor
final class MKMapItemHydrator {
    static let shared = MKMapItemHydrator()

    /// Transient in-memory session cache (cleared on app termination).
    private var sessionCache: [String: MKMapItem] = [:]
    private var inFlight: [String: Task<MKMapItem?, Never>] = [:]

    /// Resolves a single MKMapItem by its persisted Apple Place ID, falling
    /// back to a coordinate-only pin item if offline or if the venue closed.
    /// Also reconciles ID rotations via `alternateIdentifiers`.
    func resolve(
        identifierRaw: String?,
        fallbackCoordinate: CLLocationCoordinate2D,
        fallbackName: String,
        onIdentifierRotated: ((String) -> Void)? = nil
    ) async -> MKMapItem {
        if let raw = identifierRaw, !raw.isEmpty {
            if let cached = sessionCache[raw] {
                return cached
            }
            if let resolved = await fetch(raw: raw) {
                sessionCache[raw] = resolved
                if let latestRaw = resolved.identifier?.rawValue, latestRaw != raw {
                    sessionCache[latestRaw] = resolved
                    onIdentifierRotated?(latestRaw)
                }
                return resolved
            }
        }
        return fallbackMapItem(coordinate: fallbackCoordinate, name: fallbackName)
    }

    /// Pre-warms a single Place ID when the user opens a Sidequest card or
    /// Logbook detail so tapping "Place Info" opens near-instantly.
    func prewarm(identifierRaw: String?) {
        guard let raw = identifierRaw, !raw.isEmpty,
              sessionCache[raw] == nil,
              inFlight[raw] == nil else { return }
        _ = startFetchTask(raw: raw)
    }

    /// Stores a live MKMapItem discovered during this session in RAM only.
    func remember(_ item: MKMapItem) {
        guard let raw = item.identifier?.rawValue else { return }
        sessionCache[raw] = item
        for alt in item.alternateIdentifiers {
            sessionCache[alt.rawValue] = item
        }
    }

    /// Extracts coordinate cleanly across iOS 18.6+ and iOS 26+.
    nonisolated static func coordinate(of item: MKMapItem) -> CLLocationCoordinate2D {
        if #available(iOS 26.0, *) {
            return item.location.coordinate
        }
        return item.placemark.coordinate
    }

    /// Extracts best-effort city/locality name across iOS 18.6+ and iOS 26+.
    nonisolated static func locality(of item: MKMapItem) -> String? {
        if #available(iOS 26.0, *) {
            return item.addressRepresentations?.cityName
        }
        return item.placemark.locality
    }

    // MARK: Internals

    private func fetch(raw: String) async -> MKMapItem? {
        if let existing = inFlight[raw] {
            return await existing.value
        }
        return await startFetchTask(raw: raw).value
    }

    @discardableResult
    private func startFetchTask(raw: String) -> Task<MKMapItem?, Never> {
        let task = Task<MKMapItem?, Never> { [weak self] in
            defer { self?.inFlight[raw] = nil }
            guard let id = MKMapItem.Identifier(rawValue: raw) else { return nil }
            let request = MKMapItemRequest(mapItemIdentifier: id)
            return try? await request.mapItem
        }
        inFlight[raw] = task
        return task
    }

    private func fallbackMapItem(coordinate: CLLocationCoordinate2D, name: String) -> MKMapItem {
        let item: MKMapItem
        if #available(iOS 26.0, *) {
            item = MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: nil)
        } else {
            item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        }
        item.name = name
        return item
    }
}
