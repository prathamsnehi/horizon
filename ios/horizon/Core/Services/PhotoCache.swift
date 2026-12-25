//
//  PhotoCache.swift
//  horizon
//
//  UUID + pixel-size keyed decoded image cache with accurate decoded-bitmap
//  RAM accounting and off-main-thread ImageIO downsampling for Apple Photos–
//  style map thumbnails and journal photos.
//

import ImageIO
import UIKit

enum PhotoCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 64 * 1024 * 1024 // 64 MB decoded bitmap bytes
        return cache
    }()

    /// Synchronously retrieves a cached image for a stable key + pixel size.
    static func cachedImage(id: UUID, maxPixelSize: Int) -> UIImage? {
        cache.object(forKey: cacheKey(id: id, maxPixelSize: maxPixelSize))
    }

    /// Decodes (and caches) a downsampled thumbnail synchronously if needed.
    /// Prefer `thumbnail(for:id:maxPixelSize:)` off the main thread for grids/maps.
    static func image(for data: Data, id: UUID, maxPixelSize: Int = 600) -> UIImage? {
        let key = cacheKey(id: id, maxPixelSize: maxPixelSize)
        if let hit = cache.object(forKey: key) { return hit }
        guard let decoded = downsample(data: data, maxPixelSize: maxPixelSize) else { return nil }
        cache.setObject(decoded, forKey: key, cost: decodedMemoryCost(decoded))
        return decoded
    }

    /// Decodes a lightweight thumbnail asynchronously off `@MainActor`.
    nonisolated static func thumbnail(for data: Data, id: UUID, maxPixelSize: Int = 140) async -> UIImage? {
        let keyString = "\(id.uuidString)-\(maxPixelSize)"
        if let hit = await MainActor.run(body: { cache.object(forKey: keyString as NSString) }) {
            return hit
        }
        let decoded = await Task.detached(priority: .userInitiated) {
            downsample(data: data, maxPixelSize: maxPixelSize)
        }.value
        guard let decoded else { return nil }
        await MainActor.run {
            cache.setObject(decoded, forKey: keyString as NSString, cost: decodedMemoryCost(decoded))
        }
        return decoded
    }

    static func invalidate(id: UUID) {
        for size in [140, 200, 600, 1200, 2048] {
            cache.removeObject(forKey: cacheKey(id: id, maxPixelSize: size))
        }
    }

    /// Downscales a user photo off-main-thread before saving into CloudKit:
    /// - Full-res QuestPhoto: max 2048 px @ 0.80 JPEG (~400 KB–1.2 MB)
    /// - Inline Quest.coverThumbnailData: max 200 px @ 0.72 JPEG (~12–20 KB)
    nonisolated static func prepareForStorage(_ image: UIImage) -> (full: Data?, coverThumbnail: Data?) {
        guard let rawJPEG = image.jpegData(compressionQuality: 0.92) else { return (nil, nil) }
        let fullImage = downsample(data: rawJPEG, maxPixelSize: 2048) ?? image
        let thumbImage = downsample(data: rawJPEG, maxPixelSize: 200) ?? image
        return (
            full: fullImage.jpegData(compressionQuality: 0.80),
            coverThumbnail: thumbImage.jpegData(compressionQuality: 0.72)
        )
    }

    nonisolated static func makeCoverThumbnail(from data: Data) -> Data? {
        downsample(data: data, maxPixelSize: 200)?.jpegData(compressionQuality: 0.72)
    }

    // MARK: Internals

    nonisolated private static func cacheKey(id: UUID, maxPixelSize: Int) -> NSString {
        "\(id.uuidString)-\(maxPixelSize)" as NSString
    }

    nonisolated private static func downsample(data: Data, maxPixelSize: Int) -> UIImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return UIImage(data: data)
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return UIImage(data: data)
        }
        return UIImage(cgImage: cgImage)
    }

    nonisolated private static func decodedMemoryCost(_ image: UIImage) -> Int {
        if let cg = image.cgImage {
            return cg.bytesPerRow * cg.height
        }
        return Int(image.size.width * image.size.height * image.scale * image.scale * 4)
    }
}
