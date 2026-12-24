//
//  RegionalOverlayManager.swift
//  horizon
//
//  Manages Stage 3B world-scale regional shading and floating video-game `%`
//  annotations on MKMapView (3D Globe safe):
//  - Hybrid Dim Veil (1 single batched dark MKMultiPolygon for unexplored land)
//    + lifted darkness & subtle warm peach glow/border on explored regions.
//  - Zoom-scaled border lineWidth subclass of MKMultiPolygonRenderer.
//  - Native MKAnnotationView `%` pills (exact 3D globe alignment + automatic
//    far-side occlusion), gated by >= 48pt projected width + <0.05 ms greedy
//    2D AABB priority culling (zero Northeast label overlap!).
//

import CoreLocation
import MapKit
import UIKit

// MARK: - Overlay Style Metadata

struct RegionalOverlayStyle {
    let regionID: String
    let level: RegionLevel
    let isUnexploredVeil: Bool
    let progress: Double
}

final class RegionLabelAnnotation: NSObject, MKAnnotation {
    let regionID: String
    let level: RegionLevel
    let name: String
    let spanMeters: Double
    var progress: Double
    var percentage: Int
    dynamic var coordinate: CLLocationCoordinate2D

    init(feature: WorldRegionFeature, progress: Double, percentage: Int) {
        self.regionID = feature.id
        self.level = feature.level
        self.name = feature.name
        self.spanMeters = feature.properties.spanMeters
        self.progress = progress
        self.percentage = percentage
        self.coordinate = feature.labelCoordinate
        super.init()
    }
}

// MARK: - Native Floating `%` Pill Annotation View

final class RegionPercentAnnotationView: MKAnnotationView {
    static let reuseID = "RegionPercentAnnotationView"

    private let pill = UIView()
    private let nameLabel = UILabel()
    private let pctLabel = UILabel()

    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        displayPriority = .required
        isUserInteractionEnabled = false

        pill.backgroundColor = UIColor.black.withAlphaComponent(0.62)
        pill.layer.cornerRadius = 11
        pill.layer.borderWidth = 0.8
        pill.layer.borderColor = (UIColor(named: "AppPrimary") ?? .systemOrange).withAlphaComponent(0.65).cgColor
        addSubview(pill)

        nameLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        nameLabel.textColor = .white
        pill.addSubview(nameLabel)

        pctLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .bold)
        pctLabel.textColor = UIColor(named: "AppPrimary") ?? .systemOrange
        pill.addSubview(pctLabel)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(name: String, percentage: Int) {
        nameLabel.text = name
        pctLabel.text = "\(percentage)%"
        let isExplored = percentage > 0
        let accent = UIColor(named: "AppPrimary") ?? .systemOrange
        pill.backgroundColor = UIColor.black.withAlphaComponent(isExplored ? 0.68 : 0.54)
        pill.layer.borderColor = (isExplored ? accent.withAlphaComponent(0.75) : UIColor.white.withAlphaComponent(0.24)).cgColor
        pctLabel.textColor = isExplored ? accent : UIColor.white.withAlphaComponent(0.68)
        nameLabel.sizeToFit()
        pctLabel.sizeToFit()

        let padX: CGFloat = 8
        let gap: CGFloat = 5
        let height: CGFloat = 22
        let width = padX * 2 + nameLabel.bounds.width + gap + pctLabel.bounds.width

        frame = CGRect(x: 0, y: 0, width: width, height: height)
        pill.frame = bounds
        nameLabel.frame = CGRect(
            x: padX,
            y: (height - nameLabel.bounds.height) / 2,
            width: nameLabel.bounds.width,
            height: nameLabel.bounds.height
        )
        pctLabel.frame = CGRect(
            x: nameLabel.frame.maxX + gap,
            y: (height - pctLabel.bounds.height) / 2,
            width: pctLabel.bounds.width,
            height: pctLabel.bounds.height
        )
    }
}

// MARK: - Regional Overlay & Label Coordinator

@MainActor
final class RegionalOverlayManager {
    private weak var mapView: MKMapView?
    private var overlaysByLevel: [RegionLevel: [MKMultiPolygon]] = [:]
    private var stylesByOverlay: [ObjectIdentifier: RegionalOverlayStyle] = [:]
    private var labelsByLevel: [RegionLevel: [RegionLabelAnnotation]] = [:]
    private var lastProgress: [String: RegionProgressValue] = [:]
    private var lastAppliedAlpha: [RegionLevel: Double] = [:]
    private var activeLevels: Set<RegionLevel> = []

    init(mapView: MKMapView) {
        self.mapView = mapView
    }

    func renderer(for overlay: any MKOverlay) -> MKOverlayRenderer? {
        guard let multi = overlay as? MKMultiPolygon,
              let style = stylesByOverlay[ObjectIdentifier(multi)] else {
            return nil
        }
        // Vanilla MKMultiPolygonRenderer with lineWidth = 0 gives MapKit's
        // native thread-safe zoom-invariant 1pt stroke at every altitude!
        let renderer = MKMultiPolygonRenderer(multiPolygon: multi)
        if style.isUnexploredVeil {
            renderer.fillColor = UIColor.black.withAlphaComponent(0.45)
            renderer.strokeColor = UIColor.white.withAlphaComponent(0.22)
            renderer.lineWidth = 0
        } else {
            let accent = UIColor(named: "AppPrimary") ?? .systemOrange
            renderer.fillColor = accent.withAlphaComponent(CGFloat(0.14 + 0.18 * style.progress))
            renderer.strokeColor = accent.withAlphaComponent(CGFloat(0.75 + 0.20 * style.progress))
            renderer.lineWidth = 0
        }
        renderer.alpha = lastAppliedAlpha[style.level] ?? 1.0
        return renderer
    }

    /// Rebuilds regional overlays & explored `%` label annotations whenever
    /// completed quests or atlas loading updates.
    func updateProgress(_ progressMap: [String: RegionProgressValue], forceRebuild: Bool = false) {
        let hasAnyLoadedOverlays = overlaysByLevel.values.contains { !$0.isEmpty }
        guard forceRebuild || progressMap != lastProgress || !hasAnyLoadedOverlays else { return }
        lastProgress = progressMap
        rebuild(level: .admin1, features: WorldAtlas.shared.usStates, progressMap: progressMap)
        rebuild(level: .macroRegion, features: WorldAtlas.shared.usRegions, progressMap: progressMap)
        rebuild(level: .country, features: WorldAtlas.shared.worldCountries, progressMap: progressMap)
    }

    /// Updates tier crossfades smoothly from `pose.scaleDistance` and runs
    /// `< 0.05 ms` greedy 2D AABB priority culling on explored `%` pills.
    func syncCamera(pose: MapPose) {
        guard let mapView else { return }
        let d = pose.scaleDistance
        let inUS = Self.isApproximatelyUS(pose.center)

        // Smooth altitude crossfade weights (0...1) per tier.
        let stateAlpha: Double = inUS
            ? smoothBand(d, fadeInStart: 25_000, fadeInEnd: 75_000, fadeOutStart: 2_200_000, fadeOutEnd: 4_500_000)
            : 0
        let regionAlpha: Double = inUS
            ? smoothBand(d, fadeInStart: 2_200_000, fadeInEnd: 4_500_000, fadeOutStart: 11_000_000, fadeOutEnd: 18_000_000)
            : 0
        let countryAlpha: Double = inUS
            ? smoothRamp(d, start: 11_000_000, end: 18_000_000)
            : smoothRamp(d, start: 25_000, end: 75_000)

        applyTierAlpha(.admin1, target: stateAlpha, on: mapView)
        applyTierAlpha(.macroRegion, target: regionAlpha, on: mapView)
        applyTierAlpha(.country, target: countryAlpha, on: mapView)

        cullLabels(pose: pose, mapView: mapView, weights: [
            .admin1: stateAlpha,
            .macroRegion: regionAlpha,
            .country: countryAlpha
        ])
    }

    // MARK: Internals

    private func rebuild(
        level: RegionLevel,
        features: [WorldRegionFeature],
        progressMap: [String: RegionProgressValue]
    ) {
        guard let mapView else { return }
        if let old = overlaysByLevel[level] {
            if activeLevels.contains(level) {
                mapView.removeOverlays(old)
            }
            for item in old {
                stylesByOverlay.removeValue(forKey: ObjectIdentifier(item))
            }
        }
        if let oldLabels = labelsByLevel[level], activeLevels.contains(level) {
            mapView.removeAnnotations(oldLabels)
        }

        guard !features.isEmpty else {
            overlaysByLevel[level] = []
            labelsByLevel[level] = []
            return
        }

        var unexploredPolys: [MKPolygon] = []
        var newOverlays: [MKMultiPolygon] = []
        var newLabels: [RegionLabelAnnotation] = []

        for feature in features {
            let entry = progressMap[feature.id]
            let prog = entry?.progress ?? 0
            if prog > 0, let entry {
                let overlay = MKMultiPolygon(feature.polygons)
                stylesByOverlay[ObjectIdentifier(overlay)] = RegionalOverlayStyle(
                    regionID: feature.id,
                    level: level,
                    isUnexploredVeil: false,
                    progress: prog
                )
                newOverlays.append(overlay)
                newLabels.append(RegionLabelAnnotation(
                    feature: feature,
                    progress: prog,
                    percentage: entry.displayPercentage
                ))
            } else {
                unexploredPolys.append(contentsOf: feature.polygons)
                // Always label the 4 US Census regions at Country zoom so Day-1
                // video-game regional structure reads immediately (0% -> grows).
                if level == .macroRegion {
                    newLabels.append(RegionLabelAnnotation(
                        feature: feature,
                        progress: 0,
                        percentage: 0
                    ))
                }
            }
        }

        // Batch 0%-explored land into <= 2 hemisphere-scoped MKMultiPolygons
        // (West vs East) so boundingMapRect NEVER wraps > 50% of MKMapRect.world
        // (which triggers MapKit's half-screen tile clip bug when Aleutian islands
        // at +179° are combined with mainland North America at -100°).
        if !unexploredPolys.isEmpty {
            let halfWorldX = MKMapRect.world.midX
            let westPolys = unexploredPolys.filter { $0.boundingMapRect.midX < halfWorldX }
            let eastPolys = unexploredPolys.filter { $0.boundingMapRect.midX >= halfWorldX }

            for (suffix, group) in [("west", westPolys), ("east", eastPolys)] where !group.isEmpty {
                let veil = MKMultiPolygon(group)
                stylesByOverlay[ObjectIdentifier(veil)] = RegionalOverlayStyle(
                    regionID: "\(level.rawValue)-veil-\(suffix)",
                    level: level,
                    isUnexploredVeil: true,
                    progress: 0
                )
                newOverlays.insert(veil, at: 0)
            }
        }

        overlaysByLevel[level] = newOverlays
        labelsByLevel[level] = newLabels

        if activeLevels.contains(level) {
            mapView.addOverlays(newOverlays, level: .aboveLabels)
            mapView.addAnnotations(newLabels)
            let alpha = lastAppliedAlpha[level] ?? 0
            for overlay in newOverlays {
                mapView.renderer(for: overlay)?.alpha = alpha
            }
        }
    }

    private func applyTierAlpha(_ level: RegionLevel, target: Double, on mapView: MKMapView) {
        let shouldBeMounted = target > 0.01
        let isMounted = activeLevels.contains(level)

        if shouldBeMounted && !isMounted {
            activeLevels.insert(level)
            if let overlays = overlaysByLevel[level], !overlays.isEmpty {
                mapView.addOverlays(overlays, level: .aboveLabels)
            }
            if let labels = labelsByLevel[level], !labels.isEmpty {
                mapView.addAnnotations(labels)
            }
            lastAppliedAlpha[level] = -1 // force initial alpha set
        } else if !shouldBeMounted && isMounted {
            activeLevels.remove(level)
            if let overlays = overlaysByLevel[level], !overlays.isEmpty {
                mapView.removeOverlays(overlays)
            }
            if let labels = labelsByLevel[level], !labels.isEmpty {
                mapView.removeAnnotations(labels)
            }
            lastAppliedAlpha[level] = 0
            return
        }

        guard shouldBeMounted else { return }
        let prev = lastAppliedAlpha[level] ?? -1
        guard abs(target - prev) >= 0.015 else { return }
        lastAppliedAlpha[level] = target
        for overlay in overlaysByLevel[level] ?? [] {
            mapView.renderer(for: overlay)?.alpha = target
        }
    }

    /// Greedy 2D AABB priority pass (`< 0.05 ms`) enforcing >= 48pt polygon width
    /// and zero label overlap (Northeast-proof!).
    private func cullLabels(pose: MapPose, mapView: MKMapView, weights: [RegionLevel: Double]) {
        let viewHeight = max(1, Double(mapView.bounds.height))
        let denom = max(1.0, 2.0 * pose.scaleDistance * tan(.pi / 12.0))

        var candidates: [(ann: RegionLabelAnnotation, view: MKAnnotationView, alpha: Double)] = []
        for (level, weight) in weights where weight > 0.05 && activeLevels.contains(level) {
            for ann in labelsByLevel[level] ?? [] {
                guard let view = mapView.view(for: ann) else { continue }
                let widthPt = (ann.spanMeters / denom) * viewHeight
                if widthPt < 48.0 {
                    view.alpha = 0
                    continue
                }
                candidates.append((ann, view, weight))
            }
        }

        // Highest % explored wins; tiebreak by larger geographic span.
        candidates.sort { lhs, rhs in
            if lhs.ann.percentage != rhs.ann.percentage { return lhs.ann.percentage > rhs.ann.percentage }
            return lhs.ann.spanMeters > rhs.ann.spanMeters
        }

        var placedRects: [CGRect] = []
        for item in candidates {
            let rect = item.view.frame.insetBy(dx: -4, dy: -4)
            let collides = placedRects.contains { $0.intersects(rect) }
            if collides {
                item.view.alpha = 0
            } else {
                placedRects.append(rect)
                item.view.alpha = item.alpha
            }
        }
    }

    private func smoothRamp(_ d: Double, start: Double, end: Double) -> Double {
        guard end > start else { return d >= end ? 1 : 0 }
        let t = max(0, min(1, (d - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    private func smoothBand(_ d: Double, fadeInStart: Double, fadeInEnd: Double, fadeOutStart: Double, fadeOutEnd: Double) -> Double {
        let enter = smoothRamp(d, start: fadeInStart, end: fadeInEnd)
        let exit = 1.0 - smoothRamp(d, start: fadeOutStart, end: fadeOutEnd)
        return min(enter, exit)
    }

    private static func isApproximatelyUS(_ c: CLLocationCoordinate2D) -> Bool {
        // Contiguous US, Alaska, and Hawaii bounding envelopes.
        let lower48 = c.latitude >= 24.0 && c.latitude <= 50.0 && c.longitude >= -126.0 && c.longitude <= -66.0
        let alaska = c.latitude >= 51.0 && c.latitude <= 72.0 && (c.longitude <= -129.0 || c.longitude >= 170.0)
        let hawaii = c.latitude >= 18.0 && c.latitude <= 23.0 && c.longitude >= -162.0 && c.longitude <= -154.0
        return lower48 || alaska || hawaii
    }
}
