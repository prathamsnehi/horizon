//
//  CompletedGallerySection.swift
//  horizon
//
//  Photo gallery backed by child QuestPhoto records (1 CKAsset per photo)
//  and PhotoCache UUID-keyed downsampling.
//

import PhotosUI
import SwiftData
import SwiftUI

struct CompletedGallerySection: View {
    @Bindable var quest: Quest
    let isEditing: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(WorldStore.self) private var worldStore
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Eyebrow(text: "The Gallery", color: Color("AppPrimary"), number: "01")

            let ordered = quest.orderedPhotos
            if !ordered.isEmpty {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(ordered, id: \.id) { photo in
                        if let data = photo.imageData,
                           let image = PhotoCache.image(for: data, id: photo.id, maxPixelSize: 600) {
                            RemovablePhotoThumbnail(
                                image: image,
                                onRemove: isEditing && ordered.count > 1 ? { remove(photo) } : nil
                            )
                        }
                    }
                }
            }

            if isEditing {
                HStack(spacing: 10) {
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: 8,
                        matching: .images
                    ) {
                        PhotoSourceLabel(icon: "photo.on.rectangle.angled", text: "Add photos")
                    }
                    .buttonStyle(PressableButtonStyle())

                    if CameraPicker.isAvailable {
                        Button {
                            showCamera = true
                        } label: {
                            PhotoSourceLabel(icon: "camera", text: "Take photo")
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        add(image)
                    }
                }
                pickerItems = []
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { add($0) }
                .ignoresSafeArea()
        }
    }

    private func add(_ image: UIImage) {
        let prepared = PhotoCache.prepareForStorage(image)
        guard let full = prepared.full else { return }
        quest.addJournalPhoto(full, coverThumbnail: prepared.coverThumbnail, in: modelContext)
        try? modelContext.save()
        PhotoCache.invalidate(id: quest.id)
        worldStore.refresh()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func remove(_ photo: QuestPhoto) {
        let remaining = quest.orderedPhotos.filter { $0.id != photo.id }
        let newCover = remaining.first?.imageData.flatMap { PhotoCache.makeCoverThumbnail(from: $0) }
        quest.removeJournalPhoto(photo, newCoverThumbnail: newCover, in: modelContext)
        try? modelContext.save()
        PhotoCache.invalidate(id: quest.id)
        PhotoCache.invalidate(id: photo.id)
        worldStore.refresh()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
