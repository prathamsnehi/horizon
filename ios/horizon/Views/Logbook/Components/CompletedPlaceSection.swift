//
//  CompletedPlaceSection.swift
//  horizon
//
//  Where this quest happened: photo, address, map, editorial note. No
//  travel logistics — the journey is already done.
//

import SwiftUI

struct CompletedPlaceSection: View {
    let location: LocationInformation
    let photoData: Data?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "The Place", color: Color("AppPrimary"), number: "03")

            Color.clear
                .frame(height: 170)
                .overlay {
                    HeroImageView(photoData: photoData)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))

            PlaceAddress(location: location)

            QuestMapCard(location: location)
                .padding(.top, 4)

            PlaceNote(location: location)
        }
    }
}
