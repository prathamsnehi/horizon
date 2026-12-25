//
//  MapAtlas.swift
//  horizon
//
//  Rolling world-scale tangent-plane meter projection with antimeridian
//  wrapping, Double-accumulated 4-octave cloud UV phase continuity,
//  <= 128-pocket GPU spatial LOD coalescing, and 24-ray analytic Smart
//  Frontier Peek framing (~0.03 ms).
//

import CoreGraphics
import CoreLocation
import Foundation
import MapKit
import simd

struct CloudUVPhases: Equatable, Sendable {
    var phaseA = SIMD4<Float>(0, 0, 0, 0) // octave 1 (1950m) xy, octave 2 (816m rotated) zw
    var phaseB = SIMD4<Float>(0, 0, 0, 0) // octave 3 (327m yx) xy, octave 4 (126m) zw

    private var d1 = SIMD2<Double>(0, 0)
    private var d2 = SIMD2<Double>(0, 0)
    private var d3 = SIMD2<Double>(0, 0)
    private var d4 = SIMD2<Double>(0, 0)

    mutating func accumulateShift(dx: Double, dy: Double) {
        d1 = wrap(d1 + SIMD2<Double>(dx / 1950.0, dy / 1950.0))

        // Matches float2x2(0.8, 0.6, -0.6, 0.8) in Discovery.metal (column-major).
        let rotX = 0.8 * dx - 0.6 * dy
        let rotY = 0.6 * dx + 0.8 * dy
        d2 = wrap(d2 + SIMD2<Double>(rotX / 816.0, rotY / 816.0))

        // Matches p.yx / 327.0
        d3 = wrap(d3 + SIMD2<Double>(dy / 327.0, dx / 327.0))

        // Matches ground / 126.0
        d4 = wrap(d4 + SIMD2<Double>(dx / 126.0, dy / 126.0))

        phaseA = SIMD4<Float>(Float(d1.x), Float(d1.y), Float(d2.x), Float(d2.y))
        phaseB = SIMD4<Float>(Float(d3.x), Float(d3.y), Float(d4.x), Float(d4.y))
    }

    private func wrap(_ v: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2<Double>(
            v.x - floor(v.x),
            v.y - floor(v.y)
        )
    }
}

struct MapAtlas: Equatable, Sendable {
    let origin: CLLocationCoordinate2D
    private let reference: MKMapPoint
    let scale: Double // meters per MKMapPoint at origin latitude

    init(_ latitude: Double, _ longitude: Double) {
        let clampedLat = max(-85.0, min(85.0, latitude))
        origin = CLLocationCoordinate2D(latitude: clampedLat, longitude: longitude)
        reference = MKMapPoint(origin)
        scale = MKMetersPerMapPointAtLatitude(clampedLat)
    }

    init(_ coordinate: CLLocationCoordinate2D) {
        self.init(coordinate.latitude, coordinate.longitude)
    }

    static func == (lhs: MapAtlas, rhs: MapAtlas) -> Bool {
        lhs.origin.latitude == rhs.origin.latitude && lhs.origin.longitude == rhs.origin.longitude
    }

    /// Projects a coordinate to local meters east (+x) and south (+y), wrapping
    /// cleanly across the antimeridian (±180°).
    func local(_ coordinate: CLLocationCoordinate2D) -> CGPoint {
        let p = MKMapPoint(coordinate)
        let worldW = MKMapSize.world.width
        var dx = p.x - reference.x
        if dx > worldW * 0.5 { dx -= worldW }
        else if dx < -worldW * 0.5 { dx += worldW }
        return CGPoint(x: dx * scale, y: (p.y - reference.y) * scale)
    }

    func mapPoint(_ point: CGPoint) -> MKMapPoint {
        let worldW = MKMapSize.world.width
        var x = reference.x + Double(point.x) / scale
        if x < 0 { x += worldW }
        else if x >= worldW { x -= worldW }
        return MKMapPoint(x: x, y: reference.y + Double(point.y) / scale)
    }

    func coordinate(_ point: CGPoint) -> CLLocationCoordinate2D {
        mapPoint(point).coordinate
    }
}

nonisolated struct DiscoveryArea: Equatable, Sendable {
    let center: CGPoint
    let radius: CGFloat
    let seed: CGFloat

    var bounds: CGRect {
        let r = radius * 1.4
        return CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
    }
}

// MARK: - GPU Pocket Buffer + Spatial LOD Coalescing (<= 128 pockets = <= 2 KB)

enum GPUPocketPacker {
    static let maxPockets = 128

    /// Packs visible unlocked pockets relative to `atlas.origin` into a flat
    /// `[Float]` buffer (4 floats per pocket: x, y, radius, seed), excluding an
    /// optional `revealingID` (which is passed via the reveal uniform).
    /// When dense metro zoom-outs have > 128 pockets visible, coalesces nearby
    /// pockets on a coarse spatial grid to stay strictly inside <= 128 pockets.
    static func pack(
        pockets: [FogPocketSnapshot],
        excluding revealingID: UUID?,
        in atlas: MapAtlas,
        cameraCenterMeters: CGPoint,
        cullRadiusMeters: Double
    ) -> [Float] {
        struct LocalPocket {
            var x: Double
            var y: Double
            var r: Double
            var seed: Double
        }

        var visible: [LocalPocket] = []
        visible.reserveCapacity(min(pockets.count, maxPockets))

        for pocket in pockets {
            if pocket.id == revealingID { continue }
            let c = atlas.local(CLLocationCoordinate2D(latitude: pocket.latitude, longitude: pocket.longitude))
            let dx = Double(c.x - cameraCenterMeters.x)
            let dy = Double(c.y - cameraCenterMeters.y)
            let limit = cullRadiusMeters + pocket.radiusMeters * 1.4
            if dx * dx + dy * dy <= limit * limit {
                visible.append(LocalPocket(x: Double(c.x), y: Double(c.y), r: pocket.radiusMeters, seed: pocket.seed))
            }
        }

        // Spatial LOD coalescing when zoomed out over a dense city with > 128 unlocks.
        var cellSize = max(250.0, cullRadiusMeters / 16.0)
        while visible.count > maxPockets {
            var cells: [SIMD2<Int>: [LocalPocket]] = [:]
            for p in visible {
                let gx = Int(floor(p.x / cellSize))
                let gy = Int(floor(p.y / cellSize))
                cells[SIMD2<Int>(gx, gy), default: []].append(p)
            }
            var merged: [LocalPocket] = []
            merged.reserveCapacity(cells.count)
            for group in cells.values {
                if group.count == 1, let single = group.first {
                    merged.append(single)
                } else {
                    let count = Double(group.count)
                    let cx = group.reduce(0.0) { $0 + $1.x } / count
                    let cy = group.reduce(0.0) { $0 + $1.y } / count
                    let maxReach = group.map { hypot($0.x - cx, $0.y - cy) + $0.r }.max() ?? 200
                    let avgSeed = group[0].seed
                    merged.append(LocalPocket(x: cx, y: cy, r: min(3_200, maxReach), seed: avgSeed))
                }
            }
            visible = merged
            cellSize *= 1.6
        }

        var floats: [Float] = []
        floats.reserveCapacity(visible.count * 4)
        for p in visible {
            floats.append(Float(p.x))
            floats.append(Float(p.y))
            floats.append(Float(p.r))
            floats.append(Float(p.seed))
        }
        return floats
    }
}

// MARK: - 24-Ray Analytic Smart City-Level Frontier Peek (~0.03 ms)

enum FrontierFraming {
    static let defaultScaleDistance: Double = 2_200
    static let defaultDistance: Double = 1_650
    static let maxFogCityDistance: Double = 8_500

    /// Latitude-normalized city close-up distance so every city on Earth opens
    /// at the same visual scale and full 48° 3D tilt, safely below MapKit's
    /// internal 35° ceiling (`scaleDistance ≈ 3,800 m`).
    static func defaultDistance(atLatitude latitude: Double) -> Double {
        defaultScaleDistance * max(0.45, cos(latitude * .pi / 180))
    }

    /// Computes a smart city-level camera distance strictly inside full-fog range
    /// (`defaultDistance...8,500 m`) when the user's immediate neighborhood is mostly explored,
    /// pulling back gently just enough to show the nearest dim frontier or active pin.
    static func targetDistance(
        around center: CLLocationCoordinate2D,
        pockets: [FogPocketSnapshot],
        activePins: [MapPinSnapshot]
    ) -> Double {
        let baseDistance = defaultDistance(atLatitude: center.latitude)
        guard !pockets.isEmpty else { return baseDistance }

        let atlas = MapAtlas(center)
        let nearbyPockets = pockets.compactMap { p -> (x: Double, y: Double, r: Double)? in
            let pt = atlas.local(CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude))
            let dist = hypot(Double(pt.x), Double(pt.y))
            guard dist <= 6_000 + p.radiusMeters else { return nil }
            return (Double(pt.x), Double(pt.y), p.radiusMeters)
        }
        guard !nearbyPockets.isEmpty else { return baseDistance }

        // Cast 24 evenly spaced rays; merge [tEnter, tExit] intervals per ray.
        let rayCount = 24
        let defaultVisibleRadius = 700.0
        var exploredRatioSum = 0.0
        var nearestDimEdge = Double.infinity

        for i in 0..<rayCount {
            let theta = Double(i) * (2.0 * .pi / Double(rayCount))
            let ux = cos(theta)
            let uy = sin(theta)

            var intervals: [(Double, Double)] = []
            for p in nearbyPockets {
                // Ray-circle intersection: |t*u - c|^2 = r^2
                let proj = p.x * ux + p.y * uy
                let perpSq = (p.x * p.x + p.y * p.y) - proj * proj
                let rSq = p.r * p.r
                guard perpSq <= rSq else { continue }
                let half = sqrt(rSq - perpSq)
                let t1 = proj - half
                let t2 = proj + half
                if t2 > 0 {
                    intervals.append((max(0, t1), t2))
                }
            }

            intervals.sort { $0.0 < $1.0 }
            var mergedEnd = 0.0
            for (start, end) in intervals {
                if start <= mergedEnd + 25.0 {
                    mergedEnd = max(mergedEnd, end)
                } else {
                    break
                }
            }

            exploredRatioSum += min(mergedEnd, defaultVisibleRadius) / defaultVisibleRadius
            if mergedEnd < nearestDimEdge {
                nearestDimEdge = mergedEnd
            }
        }

        let exploredRatio = exploredRatioSum / Double(rayCount)
        guard exploredRatio > 0.70 || nearestDimEdge > 350 else {
            return baseDistance
        }

        // Also consider nearest active pin within ~5 km if one sits in the dim fog.
        let nearestActiveDist = activePins
            .map { pin -> Double in
                let pt = atlas.local(pin.coordinate)
                return hypot(Double(pt.x), Double(pt.y))
            }
            .filter { $0 > 120 && $0 < 5_000 }
            .min()

        let targetGroundRadius = max(
            nearestDimEdge * 1.45,
            (nearestActiveDist ?? 0) * 1.25
        )
        // Approximate MapKit vertical FOV (~30° full / 15° half) -> distance ≈ radius / tan(15°).
        let estimatedDistance = targetGroundRadius / tan(15.0 * .pi / 180.0)
        return min(maxFogCityDistance, max(baseDistance, estimatedDistance))
    }
}
