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

    @discardableResult
    public static func upsertCapturedItem(
        _ newItem: ClipItem,
        into snapshot: inout ClipStoreSnapshot,
        historyLimit: Int,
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
        pruneHistory(in: &snapshot, limit: historyLimit, now: now)
        return inserted
    }

    public static func pruneHistory(
        in snapshot: inout ClipStoreSnapshot,
        limit: Int,
        now: Date = Date()
    ) {
        let clampedLimit = max(20, limit)
        var uncuratedCount = 0
        var kept: [ClipItem] = []
        kept.reserveCapacity(snapshot.items.count)

        let sorted = snapshot.items.sorted { $0.lastUsedAt > $1.lastUsedAt }
        for item in sorted {
            if item.isCurated {
                kept.append(item)
            } else {
                uncuratedCount += 1
                if uncuratedCount <= clampedLimit {
                    kept.append(item)
                } else {
                    snapshot.deletedItemIDs[item.id] = now
                }
            }
        }
        snapshot.items = kept
    }

    public static func clearUncuratedHistory(
        in snapshot: inout ClipStoreSnapshot,
        now: Date = Date()
    ) -> [UUID] {
        var removed: [UUID] = []
        snapshot.items.removeAll { item in
            if item.isCurated {
                return false
            }
            removed.append(item.id)
            snapshot.deletedItemIDs[item.id] = now
            return true
        }
        return removed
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
