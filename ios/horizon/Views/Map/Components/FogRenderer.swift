//
//  FogRenderer.swift
//  horizon
//
//  North-up ground plane projection shared by Discovery.metal's inverse screen
//  mapping. Independent of terrain tiles and building heights.
//

import CoreGraphics
import MapKit

struct GroundProjection: Equatable, Sendable {
    var screen = CGPoint.zero
    var meters = CGPoint.zero
    var metersPerPoint = CGPoint(x: 1, y: 1)
    var perspective = 0.0

    init() {}

    init?(map: MKMapView, atlas: MapAtlas, pose: MapPose) {
        let origin = atlas.local(pose.center)
        let d = pose.distance * 0.06
        guard d > 0, d.isFinite else { return nil }
        func project(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let coordinate = atlas.coordinate(CGPoint(x: origin.x + x, y: origin.y + y))
            return map.convert(coordinate, toPointTo: map)
        }
        let center = map.convert(pose.center, toPointTo: map)
        let halfWidth = project(d, 0).x - center.x
        let north = center.y - project(0, -d).y
        let south = project(0, d).y - center.y
        guard halfWidth > 0, north > 0, south > 0, (halfWidth + north + south).isFinite else { return nil }
        screen = center
        meters = origin
        metersPerPoint = CGPoint(x: d / halfWidth, y: d * (1 / north + 1 / south) / 2)
        perspective = (1 / north - 1 / south) / 2
    }
}
