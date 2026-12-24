//
//  MapScreenModel.swift
//  horizon
//
//  World-scale map state & camera navigation coordinator for Horizon.
//  Owns camera flight, rolling fog reveal state, dim-fog tap target, active
//  Explore Area context, passive live GPS dot, and "Explore this area" trigger.
//

import CoreLocation
import Foundation
import SwiftUI
import UIKit

@Observable
@MainActor
final class MapScreenModel: NSObject, CLLocationManagerDelegate {
    let camera: MapCameraModel

    /// Currently inspected active Sidequest, Live Drop, or dim-fog preview card ID.
    var selectedPinID: UUID?

    /// Dim-fog coordinate tapped by the user (shows "Find Sidequests here" callout).
    var tappedDimCoordinate: CLLocationCoordinate2D?

    /// Newly completed pocket queued for the 1.2s GPU SDF reveal wave.
    private(set) var pendingReveal: FogPocketSnapshot?
    private(set) var revealingPocket: FogPocketSnapshot?

    /// Active area shown in the top Area Selector pill.
    var activeAreaName: String
    var activeAreaCoordinate: CLLocationCoordinate2D

    /// True once the user has panned > 1.5 km from their last explored center (in fog zoom).
    private(set) var showExploreThisAreaPill = false

    /// Passive live user location (populated only when When-In-Use permission is already granted).
    private(set) var userLocation: CLLocationCoordinate2D?

    @ObservationIgnored private var lastExploredCenter: CLLocationCoordinate2D
    @ObservationIgnored private var hasAppliedInitialFrontierFraming = false
    @ObservationIgnored private let locationManager = CLLocationManager()

    /// Callbacks wired by MapScreen for pin & fog taps.
    @ObservationIgnored var onTapActivePin: ((UUID) -> Void)?
    @ObservationIgnored var onTapCompletedPin: ((UUID) -> Void)?
    @ObservationIgnored var onTapDimFog: ((CLLocationCoordinate2D) -> Void)?

    init(
        initialAreaName: String = "Chicago",
        initialCenter: CLLocationCoordinate2D = CLLocationCoordinate2D(latitude: 41.88322, longitude: -87.62785)
    ) {
        self.activeAreaName = initialAreaName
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
            let movedSignificantly = Self.distanceMeters(activeAreaCoordinate, coord) > 500
            if movedSignificantly && !hasAppliedInitialFrontierFraming {
                activeAreaName = profile.exploreAreaName
                activeAreaCoordinate = coord
                lastExploredCenter = coord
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

    // MARK: Navigation

    func jumpToArea(_ area: SelectedExploreArea, pockets: [FogPocketSnapshot], activePins: [MapPinSnapshot], reducedMotion: Bool) {
        finishReveal()
        tappedDimCoordinate = nil
        selectedPinID = nil
        let coord = CLLocationCoordinate2D(latitude: area.latitude, longitude: area.longitude)
        activeAreaName = area.name
        activeAreaCoordinate = coord
        lastExploredCenter = coord
        showExploreThisAreaPill = false

        let smartDistance = FrontierFraming.targetDistance(around: coord, pockets: pockets, activePins: activePins)
        camera.fly(to: MapPose(center: coord, distance: smartDistance), animated: !reducedMotion)
    }

    func navigate(_ perspective: MapPerspective, pockets: [FogPocketSnapshot], activePins: [MapPinSnapshot], reducedMotion: Bool) {
        finishReveal()
        let anchor = userLocation ?? activeAreaCoordinate
        switch perspective {
        case .nearby:
            let smartDistance = FrontierFraming.targetDistance(around: anchor, pockets: pockets, activePins: activePins)
            camera.fly(to: MapPose(center: anchor, distance: smartDistance), animated: !reducedMotion)
        case .country:
            // Center cleanly on contiguous US if in US, framing all 4 US Census regions.
            let isUS = anchor.latitude >= 24 && anchor.latitude <= 50 && anchor.longitude >= -126 && anchor.longitude <= -66
            let targetCenter = isUS ? CLLocationCoordinate2D(latitude: 39.2, longitude: -98.5) : anchor
            let targetDistance = isUS ? 7_400_000.0 : 2_800_000.0
            camera.fly(to: MapPose(center: targetCenter, distance: targetDistance, pitch: 0), animated: !reducedMotion)
        case .globe:
            let dist = 36_000_000 * max(0.35, cos(anchor.latitude * .pi / 180))
            camera.fly(to: MapPose(center: anchor, distance: dist, pitch: 0), animated: !reducedMotion)
        }
    }

    func focusPin(at coordinate: CLLocationCoordinate2D, reducedMotion: Bool) {
        let targetDist = min(camera.pose.distance, 2_200)
        camera.fly(to: MapPose(center: coordinate, distance: max(900, targetDist)), animated: !reducedMotion)
    }

    func zoomIntoCluster(at coordinate: CLLocationCoordinate2D, reducedMotion: Bool) {
        let nextDist = max(850, camera.pose.distance * 0.35)
        camera.fly(to: MapPose(center: coordinate, distance: nextDist), animated: !reducedMotion)
    }

    func handleCameraSettled() {
        guard camera.pose.distance < 35_000 else {
            showExploreThisAreaPill = false
            return
        }
        let moved = Self.distanceMeters(camera.pose.center, lastExploredCenter)
        showExploreThisAreaPill = moved > 1_500
    }

    func markCurrentViewportExplored() {
        lastExploredCenter = camera.pose.center
        showExploreThisAreaPill = false
    }

    func currentViewportAreaTarget() -> AreaTarget {
        let center = camera.pose.center
        return AreaTarget(
            name: activeAreaName,
            latitude: center.latitude,
            longitude: center.longitude,
            searchRadiusMeters: camera.pose.visibleGroundRadiusMeters
        )
    }

    // MARK: Unlock Reveal Choreography

    func queueReveal(for quest: Quest) {
        pendingReveal = FogPocketSnapshot(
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
        pendingReveal = nil

        if !animated {
            revealingPocket = nil
            camera.activeRevealArea = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            UIAccessibility.post(notification: .announcement, argument: "\(placeName) unlocked")
            return
        }

        revealingPocket = pocket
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
        if let pending = pendingReveal {
            pendingReveal = nil
            _ = pending
        }
        revealingPocket = nil
        camera.activeRevealArea = nil
    }

    // MARK: Passive Location Updates (Never Prompts Unsolicited)

    func startPassiveLocationIfAuthorized() {
        let status = locationManager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            locationManager.startUpdatingLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self?.locationManager.startUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coord = locations.last?.coordinate else { return }
        Task { @MainActor [weak self] in
            self?.userLocation = coord
        }
    }

    private static func distanceMeters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }
}
