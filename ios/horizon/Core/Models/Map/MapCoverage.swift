import MapKit

final class MapCoverage {
    let path: CGPath
    private let atlas: MapAtlas
    // Build the distant highlight only when the camera first leaves street level.
    private(set) lazy var overlay = MKMultiPolygon(
        path.componentsSeparated(using: .evenOdd).compactMap { polygon(for: $0) }
    )

    init(path: CGPath, atlas: MapAtlas) {
        self.atlas = atlas
        self.path = path
    }

    private func polygon(for component: CGPath) -> MKPolygon? {
        var rings: [[MKMapPoint]] = []
        component.applyWithBlock { element in
            let item = element.pointee
            switch item.type {
            case .moveToPoint: rings.append([self.atlas.mapPoint(item.points[0])])
            case .addLineToPoint: rings[rings.count - 1].append(self.atlas.mapPoint(item.points[0]))
            default: break
            }
        }
        // In a connected component, the westernmost vertex belongs to
        // the exterior. Every other ring is a hole inside it.
        rings.removeAll { $0.count < 3 }
        guard !rings.isEmpty else { return nil }
        if rings.count > 1 {
            let westEdges = rings.map { $0.lazy.map(\.x).min() ?? .infinity }
            if let outer = westEdges.indices.min(by: { westEdges[$0] < westEdges[$1] }) {
                rings.swapAt(0, outer)
            }
        }
        let exterior = rings.removeFirst()
        let holes = rings.map { MKPolygon(points: $0, count: $0.count) }
        return MKPolygon(points: exterior, count: exterior.count, interiorPolygons: holes)
    }
}
