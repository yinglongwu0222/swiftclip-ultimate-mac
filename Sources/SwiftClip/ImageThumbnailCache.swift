import AppKit
import Foundation
import ImageIO
import SwiftClipCore

public final class ImageThumbnailCache: @unchecked Sendable {
    public static let shared = ImageThumbnailCache()

    private let thumbCache = NSCache<NSString, NSImage>()
    private let previewCache = NSCache<NSString, NSImage>()
    private let decodeQueue = DispatchQueue(label: "dev.yinglongwu.swiftclip.imagedecode", qos: .userInteractive, attributes: .concurrent)

    private init() {
        thumbCache.countLimit = 240
        previewCache.countLimit = 36
    }

    public func cachedThumbnail(hash: String) -> NSImage? {
        thumbCache.object(forKey: hash as NSString)
    }

    public func cachedPreview(hash: String) -> NSImage? {
        previewCache.object(forKey: hash as NSString)
    }

    public func loadThumbnail(
        hash: String,
        storage: ClipStorage,
        maxPixelSize: Int = 96,
        completion: @escaping (NSImage?) -> Void
    ) {
        if let hit = thumbCache.object(forKey: hash as NSString) {
            completion(hit)
            return
        }
        decodeQueue.async { [weak self] in
            let url = storage.blobURL(for: hash)
            let decoded = Self.downsampleImage(at: url, maxPixelSize: maxPixelSize)
            if let decoded {
                self?.thumbCache.setObject(decoded, forKey: hash as NSString)
            }
            DispatchQueue.main.async {
                completion(decoded)
            }
        }
    }

    public func loadPreview(
        hash: String,
        storage: ClipStorage,
        maxPixelSize: Int = 900,
        completion: @escaping (NSImage?) -> Void
    ) {
        if let hit = previewCache.object(forKey: hash as NSString) {
            completion(hit)
            return
        }
        decodeQueue.async { [weak self] in
            let url = storage.blobURL(for: hash)
            let decoded = Self.downsampleImage(at: url, maxPixelSize: maxPixelSize)
            if let decoded {
                self?.previewCache.setObject(decoded, forKey: hash as NSString)
            }
            DispatchQueue.main.async {
                completion(decoded)
            }
        }
    }

    private static func downsampleImage(at url: URL, maxPixelSize: Int) -> NSImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
