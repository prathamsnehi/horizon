//
//  CompletedGallerySection.swift
//  horizon
//
//  Full-bleed swipeable editorial photo hero in read mode (hidden when empty),
//  transitioning to a removable thumbnail grid + photo pickers in Edit mode.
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
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        let ordered = quest.orderedPhotos
        Group {
            if isEditing {
                editBody(ordered: ordered)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
            } else if ordered.count == 1,
                      let photo = ordered.first,
                      let data = photo.imageData,
                      let image = PhotoCache.image(for: data, id: photo.id, maxPixelSize: 1200) {
                heroImage(image)
            } else if ordered.count > 1 {
                TabView {
                    ForEach(ordered, id: \.id) { photo in
                        if let data = photo.imageData,
                           let image = PhotoCache.image(for: data, id: photo.id, maxPixelSize: 1200) {
                            heroImage(image)
                        }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
                .frame(height: 320)
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var failed = 0
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        add(image)
                    } else {
                        failed += 1
                    }
                }
                if failed > 0 {
                    errorMessage = "One or more photos couldn't be loaded."
                }
                pickerItems = []
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { add($0) }
                .ignoresSafeArea()
        }
    }

    private func heroImage(_ image: UIImage) -> some View {
        ZStack(alignment: .top) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 320)
                .clipped()

            LinearGradient(
                colors: [.black.opacity(0.35), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 100)
            .allowsHitTesting(false)
        }
        .frame(height: 320)
        .clipped()
    }

    private func editBody(ordered: [QuestPhoto]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Photos")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("AppSecondaryText"))

            if !ordered.isEmpty {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(ordered, id: \.id) { photo in
                        if let data = photo.imageData,
                           let image = PhotoCache.image(for: data, id: photo.id, maxPixelSize: 600) {
                            RemovablePhotoThumbnail(
                                image: image,
                                onRemove: ordered.count > 1 ? { remove(photo) } : nil
                            )
                        }
                    }
                }
            }

            if let errorMessage {
                SubtleInlineError(message: errorMessage)
            }

            HStack(spacing: 10) {
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: 8,
                    matching: .images
                ) {
                    Label("Add Photos", systemImage: "photo.on.rectangle.angled")
                }
                .buttonStyle(.bordered)
                .tint(.primary)

                if CameraPicker.isAvailable {
                    Button {
                        showCamera = true
                    } label: {
                        Label("Take Photo", systemImage: "camera")
                    }
                    .buttonStyle(.bordered)
                    .tint(.primary)
                }
            }
        }
    }

    private func add(_ image: UIImage) {
        errorMessage = nil
        let prepared = PhotoCache.prepareForStorage(image)
        guard let full = prepared.full else {
            errorMessage = "Couldn't prepare that photo. Try another image."
            return
        }
        quest.addJournalPhoto(full, coverThumbnail: prepared.coverThumbnail, in: modelContext)
        do {
            try modelContext.save()
            PhotoCache.invalidate(id: quest.id)
            worldStore.refresh()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } catch {
            errorMessage = "Couldn't save your photo right now. Please try again."
        }
    }

    private func remove(_ photo: QuestPhoto) {
        errorMessage = nil
        let remaining = quest.orderedPhotos.filter { $0.id != photo.id }
        let newCover = remaining.first?.imageData.flatMap { PhotoCache.makeCoverThumbnail(from: $0) }
        quest.removeJournalPhoto(photo, newCoverThumbnail: newCover, in: modelContext)
        do {
            try modelContext.save()
            PhotoCache.invalidate(id: quest.id)
            PhotoCache.invalidate(id: photo.id)
            worldStore.refresh()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } catch {
            errorMessage = "Couldn't remove that photo right now. Please try again."
        }
    }
}
