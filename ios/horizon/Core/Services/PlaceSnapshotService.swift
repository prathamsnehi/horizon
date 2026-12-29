//
//  PlaceSnapshotService.swift
//  horizon
//
//  100% Native Apple MapKit card visuals ($0, zero web scraping):
//  1. Primary hero: pitched 3D realistic satellite MKMapSnapshotter styled with
//     Horizon's dim surround + warm peach unlock-pocket preview ring.
//  2. Optional corner badge: storefront-oriented MKLookAroundSnapshotter
//     (via MKLookAroundSceneRequest(mapItem:)), bounded to max 2 concurrent
//     requests and cached transiently in memory.
//

import CoreLocation
import MapKit
import UIKit

@MainActor
final class PlaceSnapshotService {
    static let shared = PlaceSnapshotService()

    private let satelliteCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 36 * 1024 * 1024
        return c
    }()

    private let lookAroundImageCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 18 * 1024 * 1024
        return c
    }()

    /// Tracks Place IDs / coords where Look Around returned nil so we don't re-query.
    private var lookAroundMissing: Set<String> = []
    private var lookAroundSceneCache: [String: MKLookAroundScene] = [:]

    private var activeSnapshotCount = 0
    private let maxConcurrentSnapshots = 2
    private var waiters: [CheckedContinuation<Void, Never>] = []

    // MARK: Primary Hero — Pitched 3D Realistic Satellite + Unlock Ring

    func cachedSatelliteHero(questID: UUID) -> UIImage? {
        satelliteCache.object(forKey: questID.uuidString as NSString)
    }

    func satelliteHero(
        questID: UUID,
        coordinate: CLLocationCoordinate2D,
        unlockRadiusMeters: Double,
        size: CGSize = CGSize(width: 390, height: 265),
        traitCollection: UITraitCollection = .current
    ) async -> UIImage? {
        let key = questID.uuidString as NSString
        if let hit = satelliteCache.object(forKey: key) { return hit }

        await acquireSlot()
        defer { releaseSlot() }
        if Task.isCancelled { return nil }
        if let hit = satelliteCache.object(forKey: key) { return hit }

        let options = MKMapSnapshotter.Options()
        options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
        options.size = size
        options.traitCollection = traitCollection
        // Frame the unlock pocket dramatically at a ~56° 3D aerial pitch.
        let cameraDistance = min(2_200, max(420, unlockRadiusMeters * 2.8))
        options.camera = MKMapCamera(
            lookingAtCenter: coordinate,
            fromDistance: cameraDistance,
            pitch: 56,
            heading: 0
        )

        let snapshotter = MKMapSnapshotter(options: options)
        let snapshot: MKMapSnapshotter.Snapshot? = await withTaskCancellationHandler {
            try? await snapshotter.start()
        } onCancel: {
            snapshotter.cancel()
        }

        guard let snapshot else { return nil }
        let styled = Self.composeUnlockOverlay(
            snapshot: snapshot,
            coordinate: coordinate,
            unlockRadiusMeters: unlockRadiusMeters,
            size: size
        )
        let cost = Int(styled.size.width * styled.size.height * styled.scale * styled.scale * 4)
        satelliteCache.setObject(styled, forKey: key, cost: cost)
        return styled
    }

    // MARK: Optional Framed Look Around Inset (All 50 US States)

    func cachedLookAround(key: String) -> (image: UIImage, scene: MKLookAroundScene)? {
        guard let image = lookAroundImageCache.object(forKey: key as NSString),
              let scene = lookAroundSceneCache[key] else {
            return nil
        }
        return (image, scene)
    }

    func lookAroundBadge(
        key: String,
        mapItemIdentifier: String?,
        coordinate: CLLocationCoordinate2D,
        placeName: String,
        size: CGSize = CGSize(width: 96, height: 68)
    ) async -> (image: UIImage, scene: MKLookAroundScene)? {
        if let hit = cachedLookAround(key: key), hit.image.size.width >= size.width { return hit }
        if lookAroundMissing.contains(key) { return nil }

        await acquireSlot()
        defer { releaseSlot() }
        if Task.isCancelled { return nil }
        if let hit = cachedLookAround(key: key), hit.image.size.width >= size.width { return hit }

        // Reuse the scene when an Active Quests card needs a larger image than the deck badge.
        let scene: MKLookAroundScene?
        if let cached = lookAroundSceneCache[key] {
            scene = cached
        } else if let rawID = mapItemIdentifier, !rawID.isEmpty {
            let item = await MKMapItemHydrator.shared.resolve(
                identifierRaw: rawID,
                fallbackCoordinate: coordinate,
                fallbackName: placeName
            )
            scene = try? await MKLookAroundSceneRequest(mapItem: item).scene
        } else {
            scene = try? await MKLookAroundSceneRequest(coordinate: coordinate).scene
        }

        guard !Task.isCancelled else { return nil }
        guard let scene else {
            lookAroundMissing.insert(key)
            return nil
        }

        let options = MKLookAroundSnapshotter.Options()
        options.size = size
        let snapshotter = MKLookAroundSnapshotter(scene: scene, options: options)
        let snap: MKLookAroundSnapshotter.Snapshot? = await withTaskCancellationHandler {
            try? await snapshotter.snapshot
        } onCancel: {
            snapshotter.cancel()
        }

        guard let image = snap?.image else { return nil }
        lookAroundSceneCache[key] = scene
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        lookAroundImageCache.setObject(image, forKey: key as NSString, cost: cost)
        return (image, scene)
    }

    /// Pre-warms top cards in the background so swipe deck opens with zero pop-in.
    func prewarm(quests: [Quest]) {
        let topSatellite = Array(quests.prefix(4))
        let topLookAround = Array(quests.prefix(2))
        Task { [weak self] in
            guard let self else { return }
            for quest in topSatellite {
                _ = await self.satelliteHero(
                    questID: quest.id,
                    coordinate: quest.coordinate,
                    unlockRadiusMeters: quest.unlockRadiusMeters
                )
            }
            for quest in topLookAround {
                _ = await self.lookAroundBadge(
                    key: quest.id.uuidString,
                    mapItemIdentifier: quest.mkMapItemIdentifier,
                    coordinate: quest.coordinate,
                    placeName: quest.placeDisplayName
                )
            }
        }
    }

    // MARK: Concurrency Gate

    private func acquireSlot() async {
        if activeSnapshotCount < maxConcurrentSnapshots {
            activeSnapshotCount += 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
        activeSnapshotCount += 1
    }

    private func releaseSlot() {
        activeSnapshotCount = max(0, activeSnapshotCount - 1)
        if !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.resume()
        }
    }

    // MARK: Horizon Signature Unlock-Pocket Styling

    private static func composeUnlockOverlay(
        snapshot: MKMapSnapshotter.Snapshot,
        coordinate: CLLocationCoordinate2D,
        unlockRadiusMeters: Double,
        size: CGSize
    ) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            snapshot.image.draw(in: rect)

            let center = snapshot.point(for: coordinate)
            // Project a point `unlockRadiusMeters` east to size the ring accurately.
            let metersPerLonDeg = 111_320.0 * max(0.15, cos(coordinate.latitude * .pi / 180))
            let edgeCoord = CLLocationCoordinate2D(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude + unlockRadiusMeters / metersPerLonDeg
            )
            let edgePoint = snapshot.point(for: edgeCoord)
            let projectedR = max(36, min(min(size.width, size.height) * 0.38, hypot(edgePoint.x - center.x, edgePoint.y - center.y)))

            // Subtle dark edge vignette so the unlock pocket breathes clearly.
            let cg = ctx.cgContext
            let dimColors = [
                UIColor.clear.cgColor,
                UIColor.black.withAlphaComponent(0.10).cgColor,
                UIColor.black.withAlphaComponent(0.48).cgColor
            ] as CFArray
            if let radial = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: dimColors,
                locations: [0.0, 0.65, 1.0]
            ) {
                cg.drawRadialGradient(
                    radial,
                    startCenter: center,
                    startRadius: projectedR * 0.45,
                    endCenter: center,
                    endRadius: max(size.width, size.height) * 0.78,
                    options: [.drawsAfterEndLocation]
                )
            }

            // Soft cartographic radial glow + delicate hairline perimeter ring.
            let accent = UIColor(resource: .appPrimary)
            let glowColors = [
                accent.withAlphaComponent(0.18).cgColor,
                accent.withAlphaComponent(0.0).cgColor
            ] as CFArray
            if let innerGlow = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: glowColors,
                locations: [0.0, 1.0]
            ) {
                cg.drawRadialGradient(
                    innerGlow,
                    startCenter: center,
                    startRadius: 2,
                    endCenter: center,
                    endRadius: projectedR,
                    options: []
                )
            }

            let ringRect = CGRect(
                x: center.x - projectedR,
                y: center.y - projectedR * 0.72,
                width: projectedR * 2,
                height: projectedR * 1.44
            )
            let ring = UIBezierPath(ovalIn: ringRect)
            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 6, color: accent.withAlphaComponent(0.45).cgColor)
            accent.withAlphaComponent(0.55).setStroke()
            ring.lineWidth = 1.25
            ring.stroke()
            cg.restoreGState()

            // Refined glowing destination dot at center.
            let dotRect = CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)
            let dot = UIBezierPath(ovalIn: dotRect)
            cg.saveGState()
            cg.setShadow(offset: .zero, blur: 6, color: accent.withAlphaComponent(0.6).cgColor)
            accent.setFill()
            dot.fill()
            cg.restoreGState()
            UIColor.white.setStroke()
            dot.lineWidth = 2.0
            dot.stroke()
        }
    }
}
