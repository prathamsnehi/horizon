//
//  TimelineQuestRow.swift
//  horizon
//
//  Full-width flat memory row in Logbook using Quest.coverThumbnailData for
//  zero-fault scrolling.
//

import SwiftUI

struct TimelineQuestRow: View {
    let quest: Quest

    var body: some View {
        HStack(spacing: 12) {
            RowThumbnail(quest: quest)

            VStack(alignment: .leading, spacing: 3) {
                Text(quest.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 4) {
                    Text(quest.placeDisplayName)
                        .lineLimit(1)
                    if let locality = quest.locality, !locality.isEmpty {
                        Text("· \(locality)")
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(Color("AppSecondaryText"))

                if let journal = quest.journalEntry, !journal.isEmpty {
                    Text(journal)
                        .font(.caption)
                        .foregroundStyle(Color("AppSecondaryText").opacity(0.85))
                        .lineLimit(1)
                        .padding(.top, 1)
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color("AppSecondaryText").opacity(0.55))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("AppSurface"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color("AppSecondaryText").opacity(0.14), lineWidth: 0.5)
        )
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
                    Color("AppPrimary").opacity(0.14)
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(Color("AppPrimary"))
                }
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
