//
//  PhotoControls.swift
//  horizon
//
//  Photo thumbnail shared by the quest sheet and the Logbook.
//

import SwiftUI

/// Square photo thumbnail. Pass `onRemove: nil` to hide the ✕ badge.
struct RemovablePhotoThumbnail: View {
    let image: UIImage
    let onRemove: (() -> Void)?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .accessibilityElement()
            .accessibilityLabel("Photo")
            .overlay(alignment: .topTrailing) {
                if let onRemove {
                    Button(action: onRemove) {
                        Image(systemName: "xmark")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Remove photo")
                }
            }
    }
}
