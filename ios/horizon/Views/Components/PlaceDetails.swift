import MapKit
import SwiftUI

struct PlaceAddress: View {
    let location: LocationInformation

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(location.name)
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundStyle(Color("AppPrimaryText"))
            Text(location.address)
                .font(.footnote)
                .foregroundStyle(Color("AppSecondaryText"))
        }
    }
}

struct PlaceNote: View {
    let location: LocationInformation

    var body: some View {
        if !location.locationDescription.isEmpty {
            Text(location.locationDescription)
                .font(.subheadline)
                .italic()
                .foregroundStyle(Color("AppSecondaryText"))
                .padding(.leading, 13)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color("AppPrimary"))
                        .frame(width: 3)
                }
        }
    }
}

// MARK: - QuestMapCard
struct QuestMapCard: View {
    let location: LocationInformation

    @Environment(\.openURL) private var openURL

    private var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Map(initialPosition: .camera(
                MapCamera(
                    centerCoordinate: coordinate,
                    distance: 350,
                    heading: 30,
                    pitch: 75
                )
            )) {
                Annotation(location.name, coordinate: coordinate) {
                    PulsingBeacon()
                }
            }
            .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 6)

            Button {
                if !location.googleMapsURL.isEmpty, let url = URL(string: location.googleMapsURL) {
                    openURL(url)
                }
            } label: {
                HStack(spacing: 5) {
                    Text("Open in Maps")
                    Image(systemName: "arrow.up.right")
                }
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(Color("AppPrimaryText"))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .liquidGlass(in: Capsule())
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .contentShape(RoundedRectangle(cornerRadius: 24))
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Open \(location.name) in Maps")
        }
        .frame(height: 240)
    }
}

private struct PulsingBeacon: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            let progress = timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 2.2) / 2.2

            ZStack {
                Circle()
                    .stroke(Color("AppPrimary").opacity(1 - progress), lineWidth: 1.5)
                    .frame(width: 14 + 38 * progress, height: 14 + 38 * progress)

                Circle()
                    .fill(Color("AppPrimary"))
                    .frame(width: 13, height: 13)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            }
            .frame(width: 52, height: 52)
        }
    }
}
