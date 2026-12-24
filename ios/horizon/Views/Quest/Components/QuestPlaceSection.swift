import SwiftUI

// MARK: - QuestPlaceSection
struct QuestPlaceSection: View {
    let location: LocationInformation

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "The Place", number: "02")

            PlaceAddress(location: location)

            QuestTrailDivider(location: location)
                .padding(.vertical, 4)
                // Decorative animated trail; the distance/time it shows is
                // also read by the transport chips below.
                .accessibilityHidden(true)

            QuestMapCard(location: location)

            QuestTransportOptions(options: location.transportationOptions)
                .padding(.top, 4)

            PlaceNote(location: location)
        }
    }
}

// MARK: - QuestTransportOptions
struct QuestTransportOptions: View {
    let options: [TransportationOption]

    private var validOptions: [TransportationOption] {
        options.filter { $0.estimatedTravelMinutes > 0 }
    }

    var body: some View {
        if !validOptions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                MicroLabel(text: "Getting there")

                FlowLayout(spacing: 10) {
                    ForEach(validOptions, id: \.mode) { option in
                        entry(for: option)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func entry(for option: TransportationOption) -> some View {
        HStack(spacing: 5) {
            Image(systemName: option.mode.systemIconName)
                .font(.caption)
            Text("\(option.estimatedTravelMinutes) min")
                .font(.caption)
                .fontWeight(option.isRecommended ? .semibold : .regular)
        }
        .foregroundStyle(
            option.isRecommended ? Color("AppPrimary") : Color("AppSecondaryText")
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            option.isRecommended
                ? AnyShapeStyle(Color("AppPrimary").opacity(0.12))
                : AnyShapeStyle(.clear),
            in: Capsule()
        )
        .overlay(
            Capsule().strokeBorder(
                option.isRecommended
                    ? Color("AppPrimary").opacity(0.35)
                    : Color("AppSecondaryText").opacity(0.2),
                lineWidth: 1
            )
        )
    }
}

// MARK: - QuestTrailDivider
struct QuestTrailDivider: View {
    let location: LocationInformation

    var body: some View {
        let recommended = location.transportationOptions.first(where: \.isRecommended)
        let journeyLabel = journeyLabel(for: recommended)
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let phase = -CGFloat(time.truncatingRemainder(dividingBy: 1.3) / 1.3) * 9

            HStack(spacing: 12) {
                Image(systemName: recommended?.mode.systemIconName ?? "figure.walk")
                    .font(.footnote)
                    .foregroundStyle(Color("AppSecondaryText"))

                trailLine(phase: phase)

                if let journeyLabel {
                    Text(journeyLabel)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(Color("AppSecondaryText"))
                        .fixedSize()

                    trailLine(phase: phase)
                }

                Image(systemName: "mappin.and.ellipse")
                    .font(.footnote)
                    .foregroundStyle(Color("AppPrimary"))
            }
        }
    }

    private func journeyLabel(for recommended: TransportationOption?) -> String? {
        var parts: [String] = []
        if let distance = location.formattedDistanceMiles {
            parts.append(distance)
        }
        if let recommended, recommended.estimatedTravelMinutes > 0 {
            parts.append("\(recommended.estimatedTravelMinutes) min")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func trailLine(phase: CGFloat) -> some View {
        TrailLine()
            .stroke(
                Color("AppSecondaryText").opacity(0.45),
                style: StrokeStyle(
                    lineWidth: 1.5,
                    lineCap: .round,
                    dash: [1.5, 7.5],
                    dashPhase: phase
                )
            )
            .frame(height: 1.5)
    }
}

private struct TrailLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
