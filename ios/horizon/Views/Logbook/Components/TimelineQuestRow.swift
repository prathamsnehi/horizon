//
//  TimelineQuestRow.swift
//  horizon
//
//  One entry on the Logbook timeline using Quest.coverThumbnailData for
//  zero-fault scrolling.
//

import SwiftUI

struct TimelineQuestRow: View {
    let quest: Quest
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            TimelineRail(isLast: isLast)

            VStack(alignment: .leading, spacing: 10) {
                if let date = quest.completedDateLabel {
                    MicroLabel(text: date)
                }

                HStack(spacing: 12) {
                    RowThumbnail(quest: quest)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(quest.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color("AppPrimaryText"))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Color("AppSecondaryText"))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 6) {
                            Text(quest.placeDisplayName)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color("AppPrimary"))
                                .lineLimit(1)
                            if let locality = quest.locality, !locality.isEmpty {
                                Text("· \(locality)")
                                    .font(.caption2)
                                    .foregroundStyle(Color("AppSecondaryText"))
                                    .lineLimit(1)
                            }
                        }
                        .padding(.top, 2)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color("AppSecondaryText"))
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.bottom, 22)
            }
        }
    }

    private var subtitle: String {
        quest.journalEntry ?? quest.actionDescription
    }
}

private struct TimelineRail: View {
    let isLast: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "circle.fill")
                .font(.system(size: 8))
                .foregroundStyle(Color("AppPrimary"))
                .padding(.top, 3)

            if !isLast {
                Rectangle()
                    .fill(Color("AppSecondaryText").opacity(0.22))
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)
            }
        }
    }
}

private struct RowThumbnail: View {
    let quest: Quest

    var body: some View {
        Group {
            if let thumbData = quest.coverThumbnailData,
               let image = PhotoCache.image(for: thumbData, id: quest.id, maxPixelSize: 200) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let firstPhoto = quest.orderedPhotos.first,
                      let data = firstPhoto.imageData,
                      let image = PhotoCache.image(for: data, id: firstPhoto.id, maxPixelSize: 200) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color("AppPrimary").opacity(0.18)
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(Color("AppPrimary"))
                }
            }
        }
        .frame(width: 58, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
