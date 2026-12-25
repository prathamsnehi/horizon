//
//  QuestPhoto.swift
//  horizon
//
//  Child model for full-resolution journal photos. Each photo is a single
//  scalar external-storage Data property so CloudKit maps it cleanly to a
//  CKAsset with incremental per-photo sync (never [Data] on Quest).
//

import Foundation
import SwiftData

@Model
final class QuestPhoto {
    var id: UUID = UUID()
    var sortOrder: Int = 0
    var createdAt: Date = Date()

    @Attribute(.externalStorage) var imageData: Data?

    // CloudKit requires optional relationships on both sides.
    var quest: Quest?

    init(
        id: UUID = UUID(),
        sortOrder: Int = 0,
        createdAt: Date = .now,
        imageData: Data?,
        quest: Quest? = nil
    ) {
        self.id = id
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.imageData = imageData
        self.quest = quest
    }
}
