//
//  SwipeQuestCard.swift
//  horizon
//
//  A quest as a Tinder-style card. Its inputs stay constant during a drag
//  so the body is never rebuilt mid-gesture — the parent only transforms it.
//

import SwiftUI

struct SwipeQuestCard: View {
    private let photoData: Data?
    private let placeLine: String?
    private let isDescribed: Bool
    private let title: String
    private let difficulty: DifficultyRating
    private let activityTime: String
    private let comfortZoneEdges: [String]
    private let descriptionText: String
    private let categories: [String]
    let position: Int
    let total: Int
    let onPass: () -> Void
    let onCommit: () -> Void

    init(
        quest: MapQuest,
        city: MapCity,
        position: Int,
        total: Int,
        onPass: @escaping () -> Void,
        onCommit: @escaping () -> Void
    ) {
        let location = quest.locationInformation(in: city)
        self.photoData = nil
        self.placeLine = Self.formatPlaceLine(location)
        self.isDescribed = false
        self.title = quest.title
        self.difficulty = quest.difficulty(in: city)
        self.activityTime = Self.formatActivityMinutes(quest.estimatedActivityMinutes(in: city))
        self.comfortZoneEdges = []
        self.descriptionText = quest.clue
        self.categories = quest.categories(in: city)
        self.position = position
        self.total = total
        self.onPass = onPass
        self.onCommit = onCommit
    }

    init(
        quest: Quest,
        position: Int,
        total: Int,
        onPass: @escaping () -> Void,
        onCommit: @escaping () -> Void
    ) {
        self.photoData = quest.locationPhotoData
        self.placeLine = quest.locationInformation.map { Self.formatPlaceLine($0) }
        self.isDescribed = quest.origin == .described
        self.title = quest.title
        self.difficulty = quest.difficulty
        self.activityTime = quest.formattedActivityTime
        self.comfortZoneEdges = quest.pushesComfortZoneEdges
        self.descriptionText = quest.questDescription
        self.categories = quest.categories
        self.position = position
        self.total = total
        self.onPass = onPass
        self.onCommit = onCommit
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                photoSection(height: geo.size.height * 0.5)
                QuestCardDetails(
                    title: title,
                    difficulty: difficulty,
                    activityTime: activityTime,
                    comfortZoneEdges: comfortZoneEdges,
                    descriptionText: descriptionText,
                    categories: categories,
                    onPass: onPass,
                    onCommit: onCommit
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .contentShape(RoundedRectangle(cornerRadius: 32))
        .background(
            RoundedRectangle(cornerRadius: 32)
                .fill(Color("AppSurface"))
        )
    }

    // MARK: Photo

    private func photoSection(height: CGFloat) -> some View {
        Color.clear
            .frame(height: height)
            .overlay {
                HeroImageView(photoData: photoData)
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                if let placeLine {
                    HStack(spacing: 5) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(Color("AppPrimary"))
                        Text(placeLine)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .font(.footnote)
                    .fontWeight(.medium)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    // Static scrim, not glass — glass refracts the moving
                    // background while the card is being swiped.
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(14)
                }
            }
            .overlay(alignment: .topTrailing) {
                VStack(alignment: .trailing, spacing: 8) {
                    Text("\(position) of \(total)")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.45), in: Capsule())

                    if isDescribed {
                        Text("YOUR IDEA")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .tracking(1.5)
                            .foregroundStyle(Color("AppPrimary"))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(.black.opacity(0.45), in: Capsule())
                    }
                }
                .padding(14)
            }
    }

    private static func formatPlaceLine(_ location: LocationInformation) -> String {
        if let distance = location.formattedDistanceMiles {
            return "\(location.name) · \(distance)"
        }
        return location.name
    }

    private static func formatActivityMinutes(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes) min"
        }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours) hr" : "\(hours) hr \(remainder) min"
    }
}

/// The dossier details below the photo: title, difficulty, time,
/// description, category chips, and the pass/commit buttons.
private struct QuestCardDetails: View {
    let title: String
    let difficulty: DifficultyRating
    let activityTime: String
    let comfortZoneEdges: [String]
    let descriptionText: String
    let categories: [String]
    let onPass: () -> Void
    let onCommit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(Color("AppPrimaryText"))
                .lineLimit(2)

            HStack(spacing: 8) {
                DifficultyPips(difficulty: difficulty)

                Text(difficulty.displayName)
                    .foregroundStyle(difficulty.displayColor)

                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))

                Image(systemName: "clock")
                    .foregroundStyle(Color("AppSecondaryText"))
                Text(activityTime)
                    .foregroundStyle(Color("AppPrimaryText"))
            }
            .font(.footnote)
            .fontWeight(.medium)

            EdgeBadge(edges: comfortZoneEdges, limit: 1)

            Text(descriptionText)
                .font(.subheadline)
                .foregroundStyle(Color("AppSecondaryText"))
                .lineLimit(3)

            CategoryChips(categories: categories, limit: 5)

            Spacer(minLength: 0)

            DeckActionButtons(onPass: onPass, onCommit: onCommit)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 6)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
