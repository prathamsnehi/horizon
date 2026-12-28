//
//  CompletionFlowModel.swift
//  horizon
//
//  State for inline Sidequest completion in the quest detail sheet.
//  Nothing mutates the quest until complete(quest:in:) succeeds.
//

import PhotosUI
import SwiftData
import SwiftUI

@Observable
@MainActor
final class CompletionFlowModel {
    var pickedImages: [UIImage] = []
    var journalText = ""
    var perceivedBoldness: PerceivedBoldness?
    var errorMessage: String?

    /// Trust-based completion requires at least 1 photo memory (zero GPS policing).
    var canComplete: Bool { !pickedImages.isEmpty }

    func add(_ image: UIImage) {
        errorMessage = nil
        pickedImages.append(image)
    }

    func removeImage(at index: Int) {
        guard pickedImages.indices.contains(index) else { return }
        pickedImages.remove(at: index)
    }

    private func reset() {
        pickedImages = []
        journalText = ""
        perceivedBoldness = nil
        errorMessage = nil
    }

    func loadPickedItems(_ items: [PhotosPickerItem]) async {
        var failedCount = 0
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                guard !Task.isCancelled else { return }
                pickedImages.append(image)
            } else {
                failedCount += 1
            }
        }
        errorMessage = failedCount > 0
            ? "One or more photos couldn't be loaded. Try a different image."
            : nil
    }

    /// Compresses full-res photos (2048 px) + 1 cover thumbnail (200 px),
    /// writes child QuestPhoto records, and flips quest to .completed.
    func complete(quest: Quest, in context: ModelContext) -> Bool {
        guard !quest.isExpired else {
            errorMessage = "This Live Drop has ended."
            return false
        }
        guard canComplete, quest.status != .completed else { return false }

        var fullPhotos: [Data] = []
        var coverThumb: Data?

        for (index, image) in pickedImages.enumerated() {
            let prepared = PhotoCache.prepareForStorage(image)
            guard let full = prepared.full else {
                errorMessage = "Couldn’t prepare photo \(index + 1). Try another image."
                return false
            }
            fullPhotos.append(full)
            if index == 0 {
                coverThumb = prepared.coverThumbnail
            }
        }

        // A failed completion must not roll back unrelated edits in the shared context.
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                errorMessage = "Couldn’t save your changes. Try again."
                return false
            }
        }
        let trimmed = journalText.trimmingCharacters(in: .whitespacesAndNewlines)
        quest.markCompleted(
            journal: trimmed.isEmpty ? nil : trimmed,
            perceived: perceivedBoldness,
            fullResolutionPhotos: fullPhotos,
            coverThumbnail: coverThumb,
            in: context
        )
        do {
            try context.save()
        } catch {
            context.rollback()
            errorMessage = "Couldn't save your completion right now. Please try again."
            return false
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        reset()
        return true
    }
}
