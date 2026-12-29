//
//  MapScreenModel.swift
//  horizon
//
//  World-scale map state & camera navigation coordinator for Horizon.
//  Owns camera flight, rolling fog reveal state, dim-fog tap target, active
//  Explore Area context, passive live GPS dot, debounced viewport reverse-
//  geocoding, and Explore -> Map pin focus handoff.
//

import CoreLocation
import Foundation
import MapKit
import SwiftUI
import UIKit

@Observable
@MainActor
final class MapScreenModel: NSObject, CLLocationManagerDelegate {
    let camera: MapCameraModel
    @ObservationIgnored var onTapCity: ((CityArea) -> Void)?
    @ObservationIgnored var awaitingCityFrame = false
    @ObservationIgnored var awaitingLocalFix = false

    /// Currently inspected active Sidequest, Live Drop, or dim-fog preview card ID.
    var selectedPinID: UUID?

    /// Dim-fog coordinate tapped by the user (shows "Explore this spot" callout).
    var tappedDimCoordinate: CLLocationCoordinate2D?

    /// Exclude this pocket from the static fog buffer from save through the last wave frame.
    private(set) var revealingPocket: FogPocketSnapshot?
    var pendingReveal: FogPocketSnapshot? {
        camera.activeRevealArea == nil ? revealingPocket : nil
    }

    /// Saved area chosen in Explore.
    var activeAreaName: String
    var activeAreaCoordinate: CLLocationCoordinate2D

    /// Transient reverse-geocoded name for the currently panned viewport (never persisted).
    private(set) var pannedAreaName: String?

    /// True once the user has panned > 1.5 km from their last explored center (in fog zoom).
    private(set) var showExploreThisAreaPill = false

    /// Passive live user location (populated only when When-In-Use permission is already granted).
    private(set) var userLocation: CLLocationCoordinate2D?
    private(set) var locationAuthorization: CLAuthorizationStatus = .notDetermined

    /// One-shot destination from Let’s Go or the Active Quests screen.
    var pendingFocusQuestID: UUID?

    @ObservationIgnored private var lastExploredCenter: CLLocationCoordinate2D
    @ObservationIgnored private var hasAppliedInitialFrontierFraming = false
    @ObservationIgnored private var lastSyncedProfileAreaKey: String?
    @ObservationIgnored private var reverseGeocodeTask: Task<Void, Never>?
    @ObservationIgnored private var lastGeocodedCenter: CLLocationCoordinate2D?
    @ObservationIgnored private let locationManager = CLLocationManager()

    /// Callbacks wired by MapScreen for pin & fog taps.
    @ObservationIgnored var onTapActivePin: ((UUID) -> Void)?
    @ObservationIgnored var onTapCompletedPin: ((UUID) -> Void)?
    @ObservationIgnored var onTapDimFog: ((CLLocationCoordinate2D) -> Void)?

    init(
        initialAreaName: String = "Chicago",
        initialCenter: CLLocationCoordinate2D = CLLocationCoordinate2D(latitude: 41.88322, longitude: -87.62785)
    ) {
        self.activeAreaName = AreaLabelFormatter.shortDisplayName(initialAreaName)
        self.activeAreaCoordinate = initialCenter
        self.lastExploredCenter = initialCenter
        self.camera = MapCameraModel(initialCenter: initialCenter)
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        startPassiveLocationIfAuthorized()
    }

    func syncInitialProfileArea(_ profile: UserProfile?, pockets: [FogPocketSnapshot], activePins: [MapPinSnapshot], reducedMotion: Bool) {
        if let profile, let coord = profile.exploreCoordinate, !profile.exploreAreaName.isEmpty {
            let shortName = AreaLabelFormatter.shortDisplayName(profile.exploreAreaName)
            let key = Self.profileAreaKey(name: profile.exploreAreaName, coord: coord)
            if !hasAppliedInitialFrontierFraming {
                activeAreaName = shortName
                activeAreaCoordinate = coord
                lastExploredCenter = coord
                lastSyncedProfileAreaKey = key
                let smartDistance = FrontierFraming.targetDistance(around: coord, pockets: pockets, activePins: activePins)
                camera.fly(to: MapPose(center: coord, distance: smartDistance), animated: false)
                hasAppliedInitialFrontierFraming = true
                return
            }
        }
        guard !hasAppliedInitialFrontierFraming else { return }
        hasAppliedInitialFrontierFraming = true
        let smartDistance = FrontierFraming.targetDistance(around: activeAreaCoordinate, pockets: pockets, activePins: activePins)
        if abs(smartDistance - camera.pose.distance) > 100 {
            camera.fly(to: MapPose(center: activeAreaCoordinate, distance: smartDistance), animated: !reducedMotion)
        }
    }

    /// Syncs MapScreenModel when the user changes their Explore Area from Explore.
    func syncProfileAreaChange(_ profile: UserProfile?, pockets: [FogPocketSnapshot], activePins: [MapPinSnapshot], reducedMotion: Bool) {
        guard let profile, let coord = profile.exploreCoordinate, !profile.exploreAreaName.isEmpty else { return }
        let key = Self.profileAreaKey(name: profile.exploreAreaName, coord: coord)
        guard key != lastSyncedProfileAreaKey else { return }
        let area = SelectedExploreArea(name: profile.exploreAreaName, latitude: coord.latitude, longitude: coord.longitude)
        jumpToArea(area, pockets: pockets, activePins: activePins, reducedMotion: reducedMotion)
    }

    func consumePendingFocusQuestID() -> UUID? {
        let id = pendingFocusQuestID
        pendingFocusQuestID = nil
        return id
    }

    // MARK: Navigation

    func jumpToArea(_ area: SelectedExploreArea, pockets: [FogPocketSnapshot], activePins: [MapPinSnapshot], reducedMotion: Bool) {
        finishReveal()
        pendingFocusQuestID = nil
        tappedDimCoordinate = nil
        selectedPinID = nil
        reverseGeocodeTask?.cancel()
        pannedAreaName = nil
        lastGeocodedCenter = nil
        let coord = CLLocationCoordinate2D(latitude: area.latitude, longitude: area.longitude)
        awaitingCityFrame = false
        if activeAreaCoordinate.latitude != coord.latitude || activeAreaCoordinate.longitude != coord.longitude {
            camera.progress = nil
        }
        activeAreaName = AreaLabelFormatter.shortDisplayName(area.name)
        activeAreaCoordinate = coord
        lastExploredCenter = coord
        lastSyncedProfileAreaKey = Self.profileAreaKey(name: area.name, coord: coord)
        showExploreThisAreaPill = false

        let smartDistance = FrontierFraming.targetDistance(around: coord, pockets: pockets, activePins: activePins)
        camera.fly(to: MapPose(center: coord, distance: smartDistance), animated: !reducedMotion)
    }

    func navigate(_ perspective: MapPerspective, pockets: [FogPocketSnapshot], activePins: [MapPinSnapshot], reducedMotion: Bool) {
        finishReveal()
        let anchor = activeAreaCoordinate
        tappedDimCoordinate = nil
        awaitingLocalFix = false
        awaitingCityFrame = perspective == .city && camera.progress == nil
        switch perspective {
        case .local:
            let center = userLocation ?? anchor
            let distance = FrontierFraming.targetDistance(around: center, pockets: pockets, activePins: activePins)
            camera.fly(to: MapPose(center: center, distance: distance), animated: !reducedMotion)
            // Show the saved area immediately while waiting for the first location fix.
            if userLocation == nil, locationAuthorization != .denied, locationAuthorization != .restricted {
                awaitingLocalFix = true
                if locationAuthorization == .notDetermined { requestLocationAccess() }
            }
        case .city, .metro:
            let atlas = camera.progress?.atlas
            if perspective == .metro, let atlas {
                let distance = min(520_000, max(atlas.metroStart * 1.22, atlas.metro.frame.distance))
                camera.fly(to: MapPose(center: atlas.city.center, distance: distance), animated: !reducedMotion)
                return
            }
            let frame = atlas?.city.frame
            let pose = MapPose(center: frame?.center ?? anchor, distance: frame?.distance ?? 48_000)
            camera.fly(to: pose, animated: !reducedMotion)
        case .region:
            // Center symmetrically on contiguous US (coast-to-coast on portrait iPhone)
            // at scaleDistance ~13.0M (100% US Census Regions plateau).
            let isUS = anchor.latitude >= 24 && anchor.latitude <= 50 && anchor.longitude >= -126 && anchor.longitude <= -66
            let targetCenter = isUS ? CLLocationCoordinate2D(latitude: 38.5, longitude: -96.5) : anchor
            let targetDistance = isUS ? 10_200_000.0 : 3_200_000.0
            camera.fly(to: MapPose(center: targetCenter, distance: targetDistance, pitch: 0), animated: !reducedMotion)
        case .globe:
            let dist = 36_000_000 * max(0.35, cos(anchor.latitude * .pi / 180))
            camera.fly(to: MapPose(center: anchor, distance: dist, pitch: 0), animated: !reducedMotion)
        }
    }

    func focusPin(at coordinate: CLLocationCoordinate2D, offsetForCard: Bool = false, reducedMotion: Bool) {
        let targetDist = max(900, min(camera.pose.distance, 1_800))
        var targetCenter = coordinate
        if offsetForCard {
            // Heading is locked north-up, so shifting center south places the pin
            // cleanly in the open upper ~35% of the screen above the medium detail sheet.
            let southMeters = targetDist * 0.14
            targetCenter.latitude = max(-85, coordinate.latitude - southMeters / 111_320.0)
        }
        camera.fly(to: MapPose(center: targetCenter, distance: targetDist), animated: !reducedMotion)
    }

    func zoomIntoCluster(at coordinate: CLLocationCoordinate2D, reducedMotion: Bool) {
        let nextDist = max(850, camera.pose.distance * 0.35)
        camera.fly(to: MapPose(center: coordinate, distance: nextDist), animated: !reducedMotion)
    }

    func handleCameraSettled() {
        guard camera.perspective == .local else {
            showExploreThisAreaPill = false
            pannedAreaName = nil
            reverseGeocodeTask?.cancel()
            return
        }
        let center = camera.pose.center
        let moved = Self.distanceMeters(center, lastExploredCenter)
        showExploreThisAreaPill = moved > 1_500

        if showExploreThisAreaPill {
            let needsGeocode = lastGeocodedCenter.map { Self.distanceMeters(center, $0) > 1_000 } ?? true
            if needsGeocode {
                scheduleViewportReverseGeocode(for: center)
            }
        } else {
            pannedAreaName = nil
            lastGeocodedCenter = nil
            reverseGeocodeTask?.cancel()
        }
    }

    func markCurrentViewportExplored() {
        lastExploredCenter = camera.pose.center
        showExploreThisAreaPill = false
        pannedAreaName = nil
        lastGeocodedCenter = nil
        reverseGeocodeTask?.cancel()
    }

    func currentViewportAreaTarget() -> AreaTarget {
        let center = camera.pose.center
        return AreaTarget(
            name: pannedAreaName ?? activeAreaName,
            latitude: center.latitude,
            longitude: center.longitude,
            searchRadiusMeters: camera.pose.visibleGroundRadiusMeters
        )
    }

    private func scheduleViewportReverseGeocode(for coordinate: CLLocationCoordinate2D) {
        reverseGeocodeTask?.cancel()
        reverseGeocodeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self else { return }
            let resolved = await Self.reverseShortAreaName(for: coordinate)
            guard !Task.isCancelled else { return }
            self.lastGeocodedCenter = coordinate
            self.pannedAreaName = resolved
        }
    }

    private static func reverseShortAreaName(for coordinate: CLLocationCoordinate2D) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if #available(iOS 26.0, *) {
            if let req = MKReverseGeocodingRequest(location: location),
               let items = try? await req.mapItems,
               let first = items.first {
                let raw = first.addressRepresentations?.cityName
                    ?? first.addressRepresentations?.cityWithContext(.short)
                if let raw, !raw.isEmpty {
                    return AreaLabelFormatter.shortDisplayName(raw)
                }
            }
            return nil
        } else {
            if let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
                let raw = placemark.subLocality ?? placemark.locality
                if let raw, !raw.isEmpty {
                    return AreaLabelFormatter.shortDisplayName(raw)
                }
            }
            return nil
        }
    }

    // MARK: Unlock Reveal Choreography

    func queueReveal(for quest: Quest) {
        camera.activeRevealArea = nil
        revealingPocket = FogPocketSnapshot(
            id: quest.id,
            latitude: quest.latitude,
            longitude: quest.longitude,
            radiusMeters: quest.unlockRadiusMeters,
            seed: quest.unlockSeed
        )
    }

    func frameForReveal(_ pocket: FogPocketSnapshot, reducedMotion: Bool) {
        let coord = CLLocationCoordinate2D(latitude: pocket.latitude, longitude: pocket.longitude)
        let animateCamera = !reducedMotion && camera.fogOpacity > 0.3
        camera.frameUnlock(center: coord, radiusMeters: pocket.radiusMeters, animated: animateCamera)
    }

    func beginReveal(_ pocket: FogPocketSnapshot, animated: Bool, placeName: String) {
        guard pendingReveal?.id == pocket.id else { return }

        if !animated {
            finishReveal()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            UIAccessibility.post(notification: .announcement, argument: "\(placeName) unlocked")
            return
        }

        let localCenter = camera.atlas.local(CLLocationCoordinate2D(latitude: pocket.latitude, longitude: pocket.longitude))
        camera.activeRevealArea = DiscoveryArea(
            center: localCenter,
            radius: CGFloat(pocket.radiusMeters),
            seed: CGFloat(pocket.seed)
        )
        camera.revealNonce += 1
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: "\(placeName) unlocked")
    }

    func finishReveal() {
        revealingPocket = nil
        camera.activeRevealArea = nil
    }

    // MARK: Location (permission only on explicit action)

    func requestLocationAccess() {
        locationManager.requestWhenInUseAuthorization()
    }

    private func startPassiveLocationIfAuthorized() {
        locationAuthorization = locationManager.authorizationStatus
        if locationAuthorization == .authorizedWhenInUse || locationAuthorization == .authorizedAlways {
            locationManager.startUpdatingLocation()
        } else {
            locationManager.stopUpdatingLocation()
            userLocation = nil
            if locationAuthorization != .notDetermined { awaitingLocalFix = false }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in
            self?.startPassiveLocationIfAuthorized()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, location.horizontalAccuracy >= 0 else { return }
        let coord = location.coordinate
        Task { @MainActor [weak self] in
            guard let self, locationAuthorization == .authorizedWhenInUse || locationAuthorization == .authorizedAlways else { return }
            userLocation = coord
        }
    }

    private static func distanceMeters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    private static func profileAreaKey(name: String, coord: CLLocationCoordinate2D) -> String {
        "\(name)|\(Int((coord.latitude * 1_000).rounded()))|\(Int((coord.longitude * 1_000).rounded()))"
    }
}
