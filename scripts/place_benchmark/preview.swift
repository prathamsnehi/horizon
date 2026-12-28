import MapKit
import AppKit

struct Query: Decodable {
    var name: String
    var lat, lon, km: Double
}
struct Result: Encodable {
    var match: String
    var lat, lon: Double
    var address, website, phone, category: String?
    var aerial, street: String?
}

func jpeg(_ image: NSImage) -> String? {
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
    return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.80])?.base64EncodedString()
}

@main
struct Preview {
    @MainActor
    static func main() async throws {
        let queries = try JSONDecoder().decode([Query].self, from: FileHandle.standardInput.readDataToEndOfFile())
        for (index,q) in queries.enumerated() {
            let center = CLLocation(latitude: q.lat, longitude: q.lon)
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = q.name
            request.resultTypes = .pointOfInterest
            request.region = MKCoordinateRegion(center: center.coordinate, latitudinalMeters: 16000, longitudinalMeters: 16000)
            do {
                let items = try await MKLocalSearch(request: request).start().mapItems
                var result: Result?
                for item in items {
                    let loc: CLLocation
                    let address: String?
                    if #available(macOS 26, *) {
                        loc = item.location
                        address = item.address?.fullAddress
                    } else {
                        guard let l = item.placemark.location else { continue }
                        loc = l
                        address = item.placemark.title
                    }
                    guard abs(loc.distance(from: center)/1000 - q.km) < 0.65 else { continue }
                    var row = Result(match: item.name ?? "", lat: loc.coordinate.latitude, lon: loc.coordinate.longitude,
                                     address: address, website: item.url?.absoluteString, phone: item.phoneNumber,
                                     category: item.pointOfInterestCategory?.rawValue)
                    let opt = MKMapSnapshotter.Options()
                    opt.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
                    opt.camera = MKMapCamera(lookingAtCenter: loc.coordinate, fromDistance: 520, pitch: 52, heading: 0)
                    opt.size = CGSize(width: 680, height: 440)
                    if let shot = try? await MKMapSnapshotter(options: opt).start() { row.aerial = jpeg(shot.image) }
                    if let scene = try? await MKLookAroundSceneRequest(mapItem: item).scene {
                        let opts = MKLookAroundSnapshotter.Options()
                        opts.size = opt.size
                        if let shot = try? await MKLookAroundSnapshotter(scene: scene, options: opts).snapshot {
                            row.street = jpeg(shot.image)
                        }
                    }
                    result = row
                    break
                }
                let data = try JSONEncoder().encode(result)
                FileHandle.standardOutput.write(data + Data([10]))
                FileHandle.standardError.write(Data("\(index) \(q.name) → \(result?.match ?? "none") aerial \(result?.aerial != nil) street \(result?.street != nil)\n".utf8))
            } catch {
                FileHandle.standardOutput.write(Data("null\n".utf8))
                FileHandle.standardError.write(Data("\(index) \(error)\n".utf8))
            }
        }
    }
}
