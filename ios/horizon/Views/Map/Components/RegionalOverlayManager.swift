//
//  RegionalOverlayManager.swift
//  horizon
//
//  Manages world-scale regional shading and floating `%` pills on MKMapView:
//  - Pure 0% lifted Earth for explored regions (zero colored wash, zero borders)
//    contrasted against a deep #060A12 @ 58% dark veil on unexplored land.
//  - 4 mutually-exclusive geographic buckets (nonUSCountries, usStates, usRegions,
//    usCountry) so Canada/Mexico stay veiled at US zoom with zero border snaps.
//  - Vanilla MKMultiPolygonRenderer (strokeColor = nil, lineWidth = 0) stays on
//    MapKit's thread-safe native vector path with zero chunky borders.
//  - Frosted ultra-thin dark material `%` pills (only when explored > 0%) with
//    jitter-free smart-nudge collision avoidance against pins & sibling pills.
//

import CoreLocation
import MapKit
import UIKit

// MARK: - Layer Buckets & Annotations

private enum RegionalLayerBucket: String, CaseIterable, Hashable {
    case nonUSCountries
    case usStates
    case usRegions
    case usCountry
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

// MARK: - Frosted Material `%` Pill Annotation View

final class RegionPercentAnnotationView: MKAnnotationView {
    static let reuseID = "RegionPercentAnnotationView"

    private let shadowWrap = UIView()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let nameLabel = UILabel()
    private let pctLabel = UILabel()

    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        displayPriority = .required
        isUserInteractionEnabled = false

        shadowWrap.layer.shadowColor = UIColor.black.cgColor
        shadowWrap.layer.shadowOpacity = 0.28
        shadowWrap.layer.shadowRadius = 6
        shadowWrap.layer.shadowOffset = CGSize(width: 0, height: 2)
        addSubview(shadowWrap)

        blurView.layer.cornerRadius = 12
        blurView.clipsToBounds = true
        blurView.layer.borderWidth = 0.5
        blurView.layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
        shadowWrap.addSubview(blurView)

        nameLabel.font = .systemFont(ofSize: 11.5, weight: .semibold)
        nameLabel.textColor = UIColor.white.withAlphaComponent(0.95)
        blurView.contentView.addSubview(nameLabel)

        pctLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .bold)
        pctLabel.textColor = UIColor(named: "AppMapAccent") ?? UIColor(red: 1.0, green: 0.7137, blue: 0.5765, alpha: 1.0)
        blurView.contentView.addSubview(pctLabel)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(name: String, percentage: Int) {
        nameLabel.text = name
        pctLabel.text = "\(percentage)%"
        pctLabel.textColor = UIColor(named: "AppMapAccent") ?? UIColor(red: 1.0, green: 0.7137, blue: 0.5765, alpha: 1.0)
        nameLabel.sizeToFit()
        pctLabel.sizeToFit()

        let padX: CGFloat = 9
        let gap: CGFloat = 5
        let height: CGFloat = 24
        let width = padX * 2 + nameLabel.bounds.width + gap + pctLabel.bounds.width

        frame = CGRect(x: 0, y: 0, width: width, height: height)
        shadowWrap.frame = bounds
        blurView.frame = bounds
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
    private var overlaysByBucket: [RegionalLayerBucket: [MKMultiPolygon]] = [:]
    private var bucketByOverlay: [ObjectIdentifier: RegionalLayerBucket] = [:]
    private var labelsByBucket: [RegionalLayerBucket: [RegionLabelAnnotation]] = [:]
    private var lastProgress: [String: RegionProgressValue] = [:]
    private var lastAppliedAlpha: [RegionalLayerBucket: Double] = [:]
    private var activeBuckets: Set<RegionalLayerBucket> = []

    init(mapView: MKMapView) {
        self.mapView = mapView
    }

    func renderer(for overlay: any MKOverlay) -> MKOverlayRenderer? {
        guard let multi = overlay as? MKMultiPolygon,
              let bucket = bucketByOverlay[ObjectIdentifier(multi)] else {
            return nil
        }
        // Vanilla MKMultiPolygonRenderer with strokeColor = nil & lineWidth = 0
        // renders crisp, borderless dark veil on MapKit's native vector path.
        let renderer = MKMultiPolygonRenderer(multiPolygon: multi)
        renderer.fillColor = UIColor(red: 0.0235, green: 0.0392, blue: 0.0706, alpha: 0.58)
        renderer.strokeColor = nil
        renderer.lineWidth = 0
        renderer.alpha = lastAppliedAlpha[bucket] ?? 1.0
        return renderer
    }

    /// Rebuilds regional overlays & explored `%` label annotations whenever
    /// completed quests or atlas loading updates.
    func updateProgress(_ progressMap: [String: RegionProgressValue], forceRebuild: Bool = false) {
        let hasAnyLoadedOverlays = overlaysByBucket.values.contains { !$0.isEmpty }
        guard forceRebuild || progressMap != lastProgress || !hasAnyLoadedOverlays else { return }
        lastProgress = progressMap

        let allCountries = WorldAtlas.shared.worldCountries
        rebuild(
            bucket: .nonUSCountries,
            features: allCountries.filter { $0.id != "US" },
            progressMap: progressMap
        )
        rebuild(
            bucket: .usStates,
            features: WorldAtlas.shared.usStates,
            progressMap: progressMap
        )
        rebuild(
            bucket: .usRegions,
            features: WorldAtlas.shared.usRegions,
            progressMap: progressMap
        )
        rebuild(
            bucket: .usCountry,
            features: allCountries.filter { $0.id == "US" },
            progressMap: progressMap
        )
    }

    /// Updates 4-bucket crossfades smoothly from `pose.scaleDistance` and runs
    /// jitter-free smart-nudge label culling against pins & sibling pills.
    func syncCamera(pose: MapPose, obstacleRects: [CGRect] = []) {
        guard let mapView else { return }
        let d = pose.scaleDistance

        let nonUSAlpha = smoothRamp(d, start: 25_000, end: 75_000)
        let stateAlpha = smoothBand(d, fadeInStart: 25_000, fadeInEnd: 75_000, fadeOutStart: 2_200_000, fadeOutEnd: 4_500_000)
        let regionAlpha = smoothBand(d, fadeInStart: 2_200_000, fadeInEnd: 4_500_000, fadeOutStart: 15_000_000, fadeOutEnd: 21_000_000)
        let usCountryAlpha = smoothRamp(d, start: 15_000_000, end: 21_000_000)

        applyBucketAlpha(.nonUSCountries, target: nonUSAlpha, on: mapView)
        applyBucketAlpha(.usStates, target: stateAlpha, on: mapView)
        applyBucketAlpha(.usRegions, target: regionAlpha, on: mapView)
        applyBucketAlpha(.usCountry, target: usCountryAlpha, on: mapView)

        cullLabels(
            pose: pose,
            mapView: mapView,
            weights: [
                .nonUSCountries: nonUSAlpha,
                .usStates: stateAlpha,
                .usRegions: regionAlpha,
                .usCountry: usCountryAlpha
            ],
            obstacleRects: obstacleRects
        )
    }

    // MARK: Internals

    private func rebuild(
        bucket: RegionalLayerBucket,
        features: [WorldRegionFeature],
        progressMap: [String: RegionProgressValue]
    ) {
        guard let mapView else { return }
        if let old = overlaysByBucket[bucket] {
            if activeBuckets.contains(bucket) {
                mapView.removeOverlays(old)
            }
            for item in old {
                bucketByOverlay.removeValue(forKey: ObjectIdentifier(item))
            }
        }
        if let oldLabels = labelsByBucket[bucket], activeBuckets.contains(bucket) {
            mapView.removeAnnotations(oldLabels)
        }

        guard !features.isEmpty else {
            overlaysByBucket[bucket] = []
            labelsByBucket[bucket] = []
            return
        }

        var unexploredPolys: [MKPolygon] = []
        var newLabels: [RegionLabelAnnotation] = []

        for feature in features {
            let entry = progressMap[feature.id]
            let prog = entry?.progress ?? 0
            if prog > 0, let entry {
                // Pure 0% lifted Earth: mount NO overlay polygon on explored land,
                // only its frosted `%` label pill.
                newLabels.append(RegionLabelAnnotation(
                    feature: feature,
                    progress: prog,
                    percentage: entry.displayPercentage
                ))
            } else {
                unexploredPolys.append(contentsOf: feature.polygons)
            }
        }

        // Hemisphere-split unexplored polygons so no MKMultiPolygon spans > 50%
        // of MKMapRect.world (prevents MapKit half-screen tile clipping across ±180°).
        let newOverlays = Self.hemisphereOverlays(from: unexploredPolys)
        for overlay in newOverlays {
            bucketByOverlay[ObjectIdentifier(overlay)] = bucket
        }

        overlaysByBucket[bucket] = newOverlays
        labelsByBucket[bucket] = newLabels

        if activeBuckets.contains(bucket) {
            mapView.addOverlays(newOverlays, level: .aboveLabels)
            mapView.addAnnotations(newLabels)
            let alpha = lastAppliedAlpha[bucket] ?? 0
            for overlay in newOverlays {
                mapView.renderer(for: overlay)?.alpha = alpha
            }
        }
    }

    private static func hemisphereOverlays(from polygons: [MKPolygon]) -> [MKMultiPolygon] {
        guard !polygons.isEmpty else { return [] }
        let halfWorldX = MKMapRect.world.midX
        let westPolys = polygons.filter { $0.boundingMapRect.midX < halfWorldX }
        let eastPolys = polygons.filter { $0.boundingMapRect.midX >= halfWorldX }

        var result: [MKMultiPolygon] = []
        if !westPolys.isEmpty { result.append(MKMultiPolygon(westPolys)) }
        if !eastPolys.isEmpty { result.append(MKMultiPolygon(eastPolys)) }
        return result
    }

    private func applyBucketAlpha(_ bucket: RegionalLayerBucket, target: Double, on mapView: MKMapView) {
        let shouldBeMounted = target > 0.01
        let isMounted = activeBuckets.contains(bucket)

        if shouldBeMounted && !isMounted {
            activeBuckets.insert(bucket)
            if let overlays = overlaysByBucket[bucket], !overlays.isEmpty {
                mapView.addOverlays(overlays, level: .aboveLabels)
            }
            if let labels = labelsByBucket[bucket], !labels.isEmpty {
                mapView.addAnnotations(labels)
            }
            lastAppliedAlpha[bucket] = -1
        } else if !shouldBeMounted && isMounted {
            activeBuckets.remove(bucket)
            if let overlays = overlaysByBucket[bucket], !overlays.isEmpty {
                mapView.removeOverlays(overlays)
            }
            if let labels = labelsByBucket[bucket], !labels.isEmpty {
                mapView.removeAnnotations(labels)
            }
            lastAppliedAlpha[bucket] = 0
            return
        }

        guard shouldBeMounted else { return }
        let prev = lastAppliedAlpha[bucket] ?? -1
        guard abs(target - prev) >= 0.015 else { return }
        lastAppliedAlpha[bucket] = target
        for overlay in overlaysByBucket[bucket] ?? [] {
            mapView.renderer(for: overlay)?.alpha = target
        }
    }

    /// Jitter-free greedy AABB priority pass enforcing >= 48pt polygon width
    /// and smart-nudging vertically around pin obstacles & sibling pills.
    private func cullLabels(
        pose: MapPose,
        mapView: MKMapView,
        weights: [RegionalLayerBucket: Double],
        obstacleRects: [CGRect]
    ) {
        let viewHeight = max(1, Double(mapView.bounds.height))
        let denom = max(1.0, 2.0 * pose.scaleDistance * tan(.pi / 12.0))

        var candidates: [(ann: RegionLabelAnnotation, view: MKAnnotationView, alpha: Double)] = []
        for (bucket, weight) in weights where weight > 0.05 && activeBuckets.contains(bucket) {
            for ann in labelsByBucket[bucket] ?? [] {
                guard let view = mapView.view(for: ann) else { continue }
                let widthPt = (ann.spanMeters / denom) * viewHeight
                if widthPt < 48.0 {
                    view.alpha = 0
                    continue
                }
                candidates.append((ann, view, weight))
            }
        }

        candidates.sort { lhs, rhs in
            if lhs.ann.percentage != rhs.ann.percentage { return lhs.ann.percentage > rhs.ann.percentage }
            return lhs.ann.spanMeters > rhs.ann.spanMeters
        }

        let paddedObstacles = obstacleRects.map { $0.insetBy(dx: -4, dy: -4) }
        let candidateOffsets: [CGFloat] = [0, -26, 26, -38, 38]
        var placedRects: [CGRect] = []

        for item in candidates {
            let baseCenter = mapView.convert(item.ann.coordinate, toPointTo: mapView)
            let size = item.view.bounds.size
            var chosenOffset: CGFloat?

            for dy in candidateOffsets {
                let rect = CGRect(
                    x: baseCenter.x - size.width / 2,
                    y: baseCenter.y + dy - size.height / 2,
                    width: size.width,
                    height: size.height
                ).insetBy(dx: -4, dy: -4)

                let collidesLabel = placedRects.contains { $0.intersects(rect) }
                let collidesPin = paddedObstacles.contains { $0.intersects(rect) }
                if !collidesLabel && !collidesPin {
                    chosenOffset = dy
                    placedRects.append(rect)
                    break
                }
            }

            if let dy = chosenOffset {
                if abs(item.view.centerOffset.y - dy) >= 0.5 {
                    item.view.centerOffset = CGPoint(x: 0, y: dy)
                }
                item.view.alpha = item.alpha
            } else {
                item.view.alpha = 0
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
}
