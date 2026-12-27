import Foundation

public enum SyncStatus: Equatable, Sendable {
    case disabled
    case unavailable
    case syncing
    case synced(Date)
    case error(String)
}

public struct DeviceTombstoneLog: Codable, Equatable, Sendable {
    public var deviceID: String
    public var updatedAt: Date
    public var deletedItems: [UUID: Date]
    public var deletedCategories: [UUID: Date]

    public init(
        deviceID: String,
        updatedAt: Date = Date(),
        deletedItems: [UUID: Date] = [:],
        deletedCategories: [UUID: Date] = [:]
    ) {
        self.deviceID = deviceID
        self.updatedAt = updatedAt
        self.deletedItems = deletedItems
        self.deletedCategories = deletedCategories
    }
}

public struct SyncMergeOutcome: Sendable {
    public let mergedSnapshot: ClipStoreSnapshot
    public let changedLocally: Bool
    public let pushedCount: Int
    public let pulledCount: Int
}

public final class ICloudSyncEngine: @unchecked Sendable {
    public let deviceID: String
    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(deviceID: String) {
        self.deviceID = deviceID

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    public static func defaultICloudDriveRoot(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Mobile Documents", isDirectory: true)
            .appendingPathComponent("com~apple~CloudDocs", isDirectory: true)
    }

    public static func isICloudDriveAvailable(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let root = defaultICloudDriveRoot(homeDirectory: homeDirectory)
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: root.path, isDirectory: &isDir) && isDir.boolValue
    }

    public static func resolveSyncDirectory(
        customFolderPath: String?,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL? {
        if let custom = customFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        guard isICloudDriveAvailable(homeDirectory: homeDirectory) else { return nil }
        return defaultICloudDriveRoot(homeDirectory: homeDirectory)
            .appendingPathComponent("SwiftClip", isDirectory: true)
    }

    // MARK: - Bidirectional Conflict-Free Sync

    public func synchronize(
        localSnapshot: ClipStoreSnapshot,
        localStorage: ClipStorage,
        syncDirectory: URL,
        scope: SyncScope,
        maxBlobBytes: Int,
        historyLimit: Int,
        maxStorageBytes: Int64 = 0,
        autoExpireDays: Int = 0,
        now: Date = Date()
    ) throws -> SyncMergeOutcome {
        let itemsDir = syncDirectory.appendingPathComponent("items", isDirectory: true)
        let categoriesDir = syncDirectory.appendingPathComponent("categories", isDirectory: true)
        let tombstonesDir = syncDirectory.appendingPathComponent("tombstones", isDirectory: true)
        let blobsDir = syncDirectory.appendingPathComponent("blobs", isDirectory: true)

        for dir in [syncDirectory, itemsDir, categoriesDir, tombstonesDir, blobsDir] {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        // 1. Trigger download of any evicted .icloud placeholders
        triggerDownloadsIfNeeded(in: itemsDir)
        triggerDownloadsIfNeeded(in: categoriesDir)
        triggerDownloadsIfNeeded(in: tombstonesDir)
        triggerDownloadsIfNeeded(in: blobsDir)

        // 2. Read remote tombstones, categories, and items
        var mergedDeletedItems = localSnapshot.deletedItemIDs
        var mergedDeletedCategories = localSnapshot.deletedCategoryIDs

        for fileURL in jsonFiles(in: tombstonesDir) {
            if let data = coordinatedRead(at: fileURL),
               let log = try? decoder.decode(DeviceTombstoneLog.self, from: data) {
                for (id, date) in log.deletedItems {
                    if let existing = mergedDeletedItems[id] {
                        mergedDeletedItems[id] = max(existing, date)
                    } else {
                        mergedDeletedItems[id] = date
                    }
                }
                for (id, date) in log.deletedCategories {
                    if let existing = mergedDeletedCategories[id] {
                        mergedDeletedCategories[id] = max(existing, date)
                    } else {
                        mergedDeletedCategories[id] = date
                    }
                }
            }
        }

        // Prune tombstones older than 30 days to keep metadata tiny
        let tombstoneCutoff = now.addingTimeInterval(-30 * 24 * 3600)
        mergedDeletedItems = mergedDeletedItems.filter { $0.value >= tombstoneCutoff }
        mergedDeletedCategories = mergedDeletedCategories.filter { $0.value >= tombstoneCutoff }

        var remoteCategories: [ClipCategory] = []
        for fileURL in jsonFiles(in: categoriesDir) {
            if let data = coordinatedRead(at: fileURL),
               let cat = try? decoder.decode(ClipCategory.self, from: data) {
                remoteCategories.append(cat)
            }
        }

        var remoteItems: [ClipItem] = []
        for fileURL in jsonFiles(in: itemsDir) {
            if let data = coordinatedRead(at: fileURL),
               let item = try? decoder.decode(ClipItem.self, from: data) {
                remoteItems.append(item)
            }
        }

        // 3. Merge categories (LWW by updatedAt, tombstones win if newer)
        let mergedCategories = Self.mergeCategories(
            local: localSnapshot.categories,
            remote: remoteCategories,
            deleted: mergedDeletedCategories
        )

        // 4. Merge items (by ID and contentHash, union favorites & categories, tombstones win if newer)
        let mergeItemsResult = Self.mergeItems(
            local: localSnapshot.items,
            remote: remoteItems,
            deleted: mergedDeletedItems,
            validCategoryIDs: Set(mergedCategories.map(\.id))
        )

        var nextSnapshot = ClipStoreSnapshot(
            schemaVersion: localSnapshot.schemaVersion,
            items: mergeItemsResult.items,
            categories: mergedCategories,
            deletedItemIDs: mergedDeletedItems,
            deletedCategoryIDs: mergedDeletedCategories
        )
        ClipStorage.pruneHistory(
            in: &nextSnapshot,
            limit: historyLimit,
            maxStorageBytes: maxStorageBytes,
            autoExpireDays: autoExpireDays,
            now: now
        )

        // 5. Pull missing blobs for merged items into local storage
        for item in nextSnapshot.items {
            for hash in item.referencedBlobHashes where !localStorage.blobExists(hash: hash) {
                let remoteBlobURL = blobsDir.appendingPathComponent("\(hash).bin")
                if let data = coordinatedRead(at: remoteBlobURL) {
                    localStorage.writeBlob(data, knownHash: hash)
                }
            }
        }

        // 6. Push merged categories & eligible items to sync directory
        var pushedCount = 0
        let remoteCategoriesByID = Dictionary(uniqueKeysWithValues: remoteCategories.map { ($0.id, $0) })
        for category in nextSnapshot.categories {
            let needsPush: Bool
            if let existingRemote = remoteCategoriesByID[category.id] {
                needsPush = category != existingRemote && category.updatedAt >= existingRemote.updatedAt
            } else {
                needsPush = true
            }
            if needsPush {
                let target = categoriesDir.appendingPathComponent("\(category.id.uuidString).json")
                if let data = try? encoder.encode(category), coordinatedWrite(data, to: target) {
                    pushedCount += 1
                }
            }
        }

        // Remove remotely deleted category files
        for (catID, delDate) in mergedDeletedCategories {
            if let existingRemote = remoteCategoriesByID[catID], delDate >= existingRemote.updatedAt {
                let target = categoriesDir.appendingPathComponent("\(catID.uuidString).json")
                coordinatedDelete(at: target)
            }
        }

        let remoteItemsByID = Dictionary(uniqueKeysWithValues: remoteItems.map { ($0.id, $0) })
        for item in nextSnapshot.items {
            let eligible = (scope == .all) || item.isCurated
            guard eligible else { continue }

            // Push any referenced blobs within size limit (0 = unlimited)
            var blobAllowed = true
            for hash in item.referencedBlobHashes {
                let remoteBlobURL = blobsDir.appendingPathComponent("\(hash).bin")
                if !fileManager.fileExists(atPath: remoteBlobURL.path) {
                    if let localData = localStorage.readBlob(hash: hash) {
                        if maxBlobBytes <= 0 || localData.count <= maxBlobBytes {
                            _ = coordinatedWrite(localData, to: remoteBlobURL)
                        } else {
                            blobAllowed = false
                        }
                    }
                }
            }
            guard blobAllowed else { continue }

            let needsPush: Bool
            if let existingRemote = remoteItemsByID[item.id] {
                needsPush = item != existingRemote && item.updatedAt >= existingRemote.updatedAt
            } else {
                needsPush = true
            }
            if needsPush {
                let target = itemsDir.appendingPathComponent("\(item.id.uuidString).json")
                if let data = try? encoder.encode(item), coordinatedWrite(data, to: target) {
                    pushedCount += 1
                }
            }
        }

        // Remove remotely deleted item files
        for (itemID, delDate) in mergedDeletedItems {
            if let existingRemote = remoteItemsByID[itemID], delDate >= existingRemote.updatedAt {
                let target = itemsDir.appendingPathComponent("\(itemID.uuidString).json")
                coordinatedDelete(at: target)
            }
        }

        // 7. Write this device's tombstone journal if non-empty (or update existing)
        let deviceTombstoneURL = tombstonesDir.appendingPathComponent("\(deviceID).json")
        if !mergedDeletedItems.isEmpty || !mergedDeletedCategories.isEmpty {
            let log = DeviceTombstoneLog(
                deviceID: deviceID,
                updatedAt: now,
                deletedItems: mergedDeletedItems,
                deletedCategories: mergedDeletedCategories
            )
            if let data = try? encoder.encode(log) {
                _ = coordinatedWrite(data, to: deviceTombstoneURL)
            }
        }

        let changedLocally = (nextSnapshot.items != localSnapshot.items)
            || (nextSnapshot.categories != localSnapshot.categories)
            || (nextSnapshot.deletedItemIDs != localSnapshot.deletedItemIDs)
            || (nextSnapshot.deletedCategoryIDs != localSnapshot.deletedCategoryIDs)

        return SyncMergeOutcome(
            mergedSnapshot: nextSnapshot,
            changedLocally: changedLocally,
            pushedCount: pushedCount,
            pulledCount: mergeItemsResult.pulledCount
        )
    }

    // MARK: - Pure CRDT / LWW Merge Algorithms

    public static func mergeCategories(
        local: [ClipCategory],
        remote: [ClipCategory],
        deleted: [UUID: Date]
    ) -> [ClipCategory] {
        var byID: [UUID: ClipCategory] = [:]
        for cat in local {
            byID[cat.id] = cat
        }
        for cat in remote {
            if let existing = byID[cat.id] {
                if cat.updatedAt > existing.updatedAt {
                    byID[cat.id] = cat
                } else if cat.updatedAt == existing.updatedAt && cat.isCustomRenamed && !existing.isCustomRenamed {
                    byID[cat.id] = cat
                }
            } else {
                byID[cat.id] = cat
            }
        }

        let surviving = byID.values.filter { cat in
            if let delDate = deleted[cat.id], delDate >= cat.updatedAt {
                return false
            }
            return true
        }

        return surviving.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.createdAt < rhs.createdAt
        }
    }

    public static func mergeItems(
        local: [ClipItem],
        remote: [ClipItem],
        deleted: [UUID: Date],
        validCategoryIDs: Set<UUID>
    ) -> (items: [ClipItem], pulledCount: Int) {
        var byID: [UUID: ClipItem] = [:]
        for item in local {
            byID[item.id] = item
        }

        var pulledCount = 0

        for remoteItem in remote {
            if let delDate = deleted[remoteItem.id], delDate >= remoteItem.updatedAt {
                continue
            }
            if let existing = byID[remoteItem.id] {
                let merged = mergeItemPair(existing, remoteItem)
                if merged != existing {
                    pulledCount += 1
                }
                byID[remoteItem.id] = merged
            } else {
                byID[remoteItem.id] = remoteItem
                pulledCount += 1
            }
        }

        // Remove items beaten by tombstones
        let alive = byID.values.filter { item in
            if let delDate = deleted[item.id], delDate >= item.updatedAt {
                return false
            }
            return true
        }

        // Deduplicate identical contentHash created independently on two Macs
        var byHash: [String: ClipItem] = [:]
        for var item in alive {
            item.categoryIDs = item.categoryIDs.filter { validCategoryIDs.contains($0) }
            if let existing = byHash[item.contentHash] {
                byHash[item.contentHash] = mergeItemPair(existing, item)
            } else {
                byHash[item.contentHash] = item
            }
        }

        let sorted = byHash.values.sorted { lhs, rhs in
            if lhs.lastUsedAt != rhs.lastUsedAt { return lhs.lastUsedAt > rhs.lastUsedAt }
            return lhs.createdAt > rhs.createdAt
        }
        return (sorted, pulledCount)
    }

    private static func mergeItemPair(_ a: ClipItem, _ b: ClipItem) -> ClipItem {
        let newer = b.updatedAt > a.updatedAt ? b : a
        let older = b.updatedAt > a.updatedAt ? a : b

        var merged = newer
        // Preserve earliest creation timestamp and latest usage timestamp
        merged.createdAt = min(a.createdAt, b.createdAt)
        merged.lastUsedAt = max(a.lastUsedAt, b.lastUsedAt)
        merged.updatedAt = max(a.updatedAt, b.updatedAt)
        merged.useCount = max(a.useCount, b.useCount)

        // If same ID, trust newer item's explicit isFavorite/categoryIDs so un-favoriting syncs cleanly;
        // if different IDs merged by contentHash across two Macs, union favorites & categories!
        if a.id != b.id {
            merged.isFavorite = a.isFavorite || b.isFavorite
            var catSet = Set(a.categoryIDs)
            catSet.formUnion(b.categoryIDs)
            merged.categoryIDs = Array(catSet).sorted { $0.uuidString < $1.uuidString }
            // Deterministic canonical ID for identical content across devices
            merged.id = a.id.uuidString < b.id.uuidString ? a.id : b.id
        }

        if merged.title == nil { merged.title = older.title }
        if merged.ocrText == nil { merged.ocrText = older.ocrText }
        if merged.richDataBlobHash == nil { merged.richDataBlobHash = older.richDataBlobHash }
        if merged.htmlBlobHash == nil { merged.htmlBlobHash = older.htmlBlobHash }
        if merged.imageBlobHash == nil { merged.imageBlobHash = older.imageBlobHash }
        return merged
    }

    // MARK: - Coordinated File I/O & Ubiquitous Helpers

    private func triggerDownloadsIfNeeded(in directory: URL) {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: []
        ) else { return }

        for url in urls where url.pathExtension == "icloud" {
            try? fileManager.startDownloadingUbiquitousItem(at: url)
        }
    }

    private func jsonFiles(in directory: URL) -> [URL] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return urls.filter { $0.pathExtension == "json" }
    }

    private func coordinatedRead(at url: URL) -> Data? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        var coordError: NSError?
        var result: Data?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
            result = try? Data(contentsOf: readURL)
        }
        return result
    }

    private func coordinatedWrite(_ data: Data, to url: URL) -> Bool {
        var coordError: NSError?
        var success = false
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { writeURL in
            do {
                try data.write(to: writeURL, options: .atomic)
                success = true
            } catch {
                success = false
            }
        }
        return success && coordError == nil
    }

    private func coordinatedDelete(at url: URL) {
        guard fileManager.fileExists(atPath: url.path) else { return }
        var coordError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &coordError) { deleteURL in
            try? fileManager.removeItem(at: deleteURL)
        }
    }
}
