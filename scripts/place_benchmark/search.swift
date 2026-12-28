import Foundation
import MapKit

struct Probe: Decodable {
    let query: String
    let lat, lon, radius: Double
}

struct Place: Encodable {
    let name: String
    let latitude, longitude: Double
}

@main
struct Search {
    @MainActor
    static func main() async throws {
        let probes = try JSONDecoder().decode([Probe].self, from: FileHandle.standardInput.readDataToEndOfFile())
        var batches: [[Place]] = []
        for probe in probes {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = probe.query
            request.resultTypes = .pointOfInterest
            request.region = MKCoordinateRegion(
                center: .init(latitude: probe.lat, longitude: probe.lon),
                latitudinalMeters: probe.radius * 2, longitudinalMeters: probe.radius * 2
            )
            do {
                let result = try await MKLocalSearch(request: request).start()
                batches.append(result.mapItems.compactMap { item in
                    guard let name = item.name else { return nil }
                    let coordinate: CLLocationCoordinate2D
                    if #available(macOS 26, *) {
                        coordinate = item.location.coordinate
                    } else {
                        coordinate = item.placemark.coordinate
                    }
                    return Place(name: name, latitude: coordinate.latitude, longitude: coordinate.longitude)
                })
            } catch let error as MKError where error.code == .placemarkNotFound {
                batches.append([])
            } catch {
                FileHandle.standardError.write(Data("MapKit search failed for \(probe.query): \(error)\n".utf8))
                exit(1)
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(batches))
    }
}
