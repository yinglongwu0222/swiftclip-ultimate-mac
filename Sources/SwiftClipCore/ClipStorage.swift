import Foundation

public final class ClipStorage: @unchecked Sendable {
    public let baseDirectory: URL
    public let blobsDirectory: URL
    public let storeFileURL: URL
    public let settingsFileURL: URL

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil) {
        let root: URL
        if let baseDirectory {
            root = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            root = appSupport.appendingPathComponent("SwiftClip", isDirectory: true)
        }
        self.baseDirectory = root
        self.blobsDirectory = root.appendingPathComponent("blobs", isDirectory: true)
        self.storeFileURL = root.appendingPathComponent("store.json")
        self.settingsFileURL = root.appendingPathComponent("settings.json")

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        ensureDirectories()
    }

    private func ensureDirectories() {
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: blobsDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Settings

    public func loadSettings() -> ClipSettings {
        guard let data = try? Data(contentsOf: settingsFileURL),
              let decoded = try? decoder.decode(ClipSettings.self, from: data) else {
            return ClipSettings()
        }
        return decoded
    }

    public func saveSettings(_ settings: ClipSettings) {
        ensureDirectories()
        guard let data = try? encoder.encode(settings) else { return }
        try? data.write(to: settingsFileURL, options: .atomic)
    }

    // MARK: - Store Snapshot

    public func loadSnapshot() -> ClipStoreSnapshot {
        guard let data = try? Data(contentsOf: storeFileURL),
              var decoded = try? decoder.decode(ClipStoreSnapshot.self, from: data) else {
            return ClipStoreSnapshot()
        }
        if decoded.categories.isEmpty && decoded.deletedCategoryIDs.isEmpty {
            decoded.categories = ClipCategory.defaults()
        }
        decoded.categories.sort { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.createdAt < rhs.createdAt
        }
        // Auto-heal legacy multi-bucket conflicts so every item belongs cleanly to at most one bucket
        for i in decoded.items.indices {
            decoded.items[i].normalizeExclusiveBucket()
        }
        decoded.items.sort { $0.lastUsedAt > $1.lastUsedAt }
        return decoded
    }

    public func saveSnapshot(_ snapshot: ClipStoreSnapshot) {
        ensureDirectories()
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: storeFileURL, options: .atomic)
    }

    // MARK: - Content-Addressed Blobs

    public func blobURL(for hash: String) -> URL {
        blobsDirectory.appendingPathComponent("\(hash).bin")
    }

    @discardableResult
    public func writeBlob(_ data: Data, knownHash: String? = nil) -> String {
        ensureDirectories()
        let hash = knownHash ?? ContentClassifier.sha256Hex(data)
        let url = blobURL(for: hash)
        if !fileManager.fileExists(atPath: url.path) {
            try? data.write(to: url, options: .atomic)
        }
        return hash
    }

    public func readBlob(hash: String) -> Data? {
        try? Data(contentsOf: blobURL(for: hash))
    }

    public func blobExists(hash: String) -> Bool {
        fileManager.fileExists(atPath: blobURL(for: hash).path)
    }

    public func removeOrphanedBlobs(referencedHashes: Set<String>) {
        guard let files = try? fileManager.contentsOfDirectory(at: blobsDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for url in files where url.pathExtension == "bin" {
            let hash = url.deletingPathExtension().lastPathComponent
            if !referencedHashes.contains(hash) {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    public func totalDiskUsageBytes() -> Int64 {
        var total: Int64 = 0
        let urls = [storeFileURL, settingsFileURL]
        for url in urls {
            if let attrs = try? fileManager.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        if let files = try? fileManager.contentsOfDirectory(at: blobsDirectory, includingPropertiesForKeys: [.fileSizeKey]) {
            for file in files {
                if let vals = try? file.resourceValues(forKeys: [.fileSizeKey]),
                   let size = vals.fileSize {
                    total += Int64(size)
                }
            }
        }
        return total
    }

    // MARK: - Deterministic Store Mutations (Pure Helpers)

    public struct StorageBreakdown: Equatable, Sendable {
        public let uncuratedBytes: Int64
        public let curatedBytes: Int64
        public let totalBytes: Int64
        public let uncuratedCount: Int
        public let curatedCount: Int
    }

    public static func storageBreakdown(for snapshot: ClipStoreSnapshot) -> StorageBreakdown {
        var uncuratedBytes: Int64 = 0
        var curatedBytes: Int64 = 0
        var uncuratedCount = 0
        var curatedCount = 0
        for item in snapshot.items {
            let size = Int64(max(0, item.byteSize))
            if item.isCurated {
                curatedBytes += size
                curatedCount += 1
            } else {
                uncuratedBytes += size
                uncuratedCount += 1
            }
        }
        return StorageBreakdown(
            uncuratedBytes: uncuratedBytes,
            curatedBytes: curatedBytes,
            totalBytes: uncuratedBytes + curatedBytes,
            uncuratedCount: uncuratedCount,
            curatedCount: curatedCount
        )
    }

    @discardableResult
    public static func upsertCapturedItem(
        _ newItem: ClipItem,
        into snapshot: inout ClipStoreSnapshot,
        historyLimit: Int,
        maxStorageBytes: Int64 = 0,
        autoExpireDays: Int = 0,
        now: Date = Date()
    ) -> ClipItem {
        // Deduplicate by contentHash: promote existing item while keeping favorite/category curation!
        if let existingIdx = snapshot.items.firstIndex(where: { $0.contentHash == newItem.contentHash }) {
            var existing = snapshot.items[existingIdx]
            existing.lastUsedAt = now
            existing.updatedAt = now
            existing.useCount += 1
            if existing.sourceAppName == nil { existing.sourceAppName = newItem.sourceAppName }
            if existing.sourceBundleID == nil { existing.sourceBundleID = newItem.sourceBundleID }
            if existing.richDataBlobHash == nil { existing.richDataBlobHash = newItem.richDataBlobHash }
            if existing.htmlBlobHash == nil { existing.htmlBlobHash = newItem.htmlBlobHash }
            if existing.imageBlobHash == nil { existing.imageBlobHash = newItem.imageBlobHash }
            if existing.ocrText == nil { existing.ocrText = newItem.ocrText }
            snapshot.items.remove(at: existingIdx)
            snapshot.items.insert(existing, at: 0)
            snapshot.deletedItemIDs.removeValue(forKey: existing.id)
            return existing
        }

        var inserted = newItem
        inserted.lastUsedAt = now
        inserted.updatedAt = now
        snapshot.items.insert(inserted, at: 0)
        snapshot.deletedItemIDs.removeValue(forKey: inserted.id)
        pruneHistory(
            in: &snapshot,
            limit: historyLimit,
            maxStorageBytes: maxStorageBytes,
            autoExpireDays: autoExpireDays,
            now: now
        )
        return inserted
    }

    /// Triple-guard automatic cleanup:
    /// 1. Count cap (`limit`)
    /// 2. Storage byte quota (`maxStorageBytes`, 0 = unlimited)
    /// 3. Age expiry (`autoExpireDays`, 0 = never)
    /// Favorited (`isFavorite`) and Categorized (`!categoryIDs.isEmpty`) items are ALWAYS protected.
    @discardableResult
    public static func pruneHistory(
        in snapshot: inout ClipStoreSnapshot,
        limit: Int,
        maxStorageBytes: Int64 = 0,
        autoExpireDays: Int = 0,
        now: Date = Date()
    ) -> Int {
        let clampedLimit = max(20, limit)
        let expiryCutoff: Date? = autoExpireDays > 0
            ? now.addingTimeInterval(-Double(autoExpireDays) * 86_400.0)
            : nil

        var uncuratedCount = 0
        var uncuratedBytes: Int64 = 0
        var evictedCount = 0
        var kept: [ClipItem] = []
        kept.reserveCapacity(snapshot.items.count)

        let sorted = snapshot.items.sorted { $0.lastUsedAt > $1.lastUsedAt }
        for item in sorted {
            if item.isCurated {
                kept.append(item)
                continue
            }

            // Rule 1: Time expiry (oldest uncurated items)
            if let cutoff = expiryCutoff, item.lastUsedAt < cutoff {
                snapshot.deletedItemIDs[item.id] = now
                evictedCount += 1
                continue
            }

            // Rule 2: Item count cap
            let nextCount = uncuratedCount + 1
            if nextCount > clampedLimit {
                snapshot.deletedItemIDs[item.id] = now
                evictedCount += 1
                continue
            }

            // Rule 3: Storage quota cap (always allow the very newest single item so a fresh copy isn't dropped)
            let itemSize = Int64(max(0, item.byteSize))
            if maxStorageBytes > 0 && uncuratedCount > 0 && (uncuratedBytes + itemSize) > maxStorageBytes {
                snapshot.deletedItemIDs[item.id] = now
                evictedCount += 1
                continue
            }

            uncuratedCount = nextCount
            uncuratedBytes += itemSize
            kept.append(item)
        }
        snapshot.items = kept
        return evictedCount
    }

    public static func clearUncuratedHistory(
        in snapshot: inout ClipStoreSnapshot,
        now: Date = Date()
    ) -> [ClipItem] {
        var removed: [ClipItem] = []
        snapshot.items.removeAll { item in
            if item.isCurated {
                return false
            }
            removed.append(item)
            snapshot.deletedItemIDs[item.id] = now
            return true
        }
        return removed
    }

    /// Removes all items inside a specific category folder (exclusive move model).
    public static func clearNonFavoritedInCategory(
        categoryID: UUID,
        in snapshot: inout ClipStoreSnapshot,
        now: Date = Date()
    ) -> [ClipItem] {
        var removed: [ClipItem] = []
        snapshot.items.removeAll { item in
            guard item.primaryCategoryID == categoryID, !item.isFavorite else {
                return false
            }
            removed.append(item)
            snapshot.deletedItemIDs[item.id] = now
            return true
        }
        return removed
    }

    public static func restoreClearedItems(
        _ items: [ClipItem],
        into snapshot: inout ClipStoreSnapshot
    ) {
        let existingIDs = Set(snapshot.items.map(\.id))
        for item in items where !existingIDs.contains(item.id) {
            snapshot.items.append(item)
            snapshot.deletedItemIDs.removeValue(forKey: item.id)
        }
        snapshot.items.sort { $0.lastUsedAt > $1.lastUsedAt }
    }

    public static func deleteItem(
        id: UUID,
        in snapshot: inout ClipStoreSnapshot,
        now: Date = Date()
    ) -> Bool {
        guard let idx = snapshot.items.firstIndex(where: { $0.id == id }) else { return false }
        snapshot.items.remove(at: idx)
        snapshot.deletedItemIDs[id] = now
        return true
    }

    public static func deleteCategory(
        id: UUID,
        in snapshot: inout ClipStoreSnapshot,
        now: Date = Date()
    ) -> Bool {
        guard let idx = snapshot.categories.firstIndex(where: { $0.id == id }) else { return false }
        snapshot.categories.remove(at: idx)
        snapshot.deletedCategoryIDs[id] = now
        for i in snapshot.items.indices {
            if snapshot.items[i].categoryIDs.contains(id) {
                snapshot.items[i].categoryIDs.removeAll { $0 == id }
                snapshot.items[i].updatedAt = now
            }
        }
        return true
    }
}
