import Foundation
import SwiftClipCore

public final class SyncCoordinator: @unchecked Sendable {
    public var onStatusChange: ((SyncStatus) -> Void)?
    public var onRemoteMerge: ((ClipStoreSnapshot) -> Void)?

    private let engine: ICloudSyncEngine
    private let storage: ClipStorage
    private let syncQueue = DispatchQueue(label: "dev.yinglongwu.swiftclip.sync", qos: .utility)

    private var periodicTimer: DispatchSourceTimer?
    private var debounceWorkItem: DispatchWorkItem?
    private var dirWatchers: [DispatchSourceFileSystemObject] = []
    private var watchedDirectoryPath: String?

    public var snapshotProvider: () -> ClipStoreSnapshot
    public var settingsProvider: () -> ClipSettings

    public init(
        deviceID: String,
        storage: ClipStorage,
        snapshotProvider: @escaping () -> ClipStoreSnapshot,
        settingsProvider: @escaping () -> ClipSettings
    ) {
        self.engine = ICloudSyncEngine(deviceID: deviceID)
        self.storage = storage
        self.snapshotProvider = snapshotProvider
        self.settingsProvider = settingsProvider
    }

    deinit {
        stop()
    }

    public func start() {
        stop()
        configureWatchers()

        let timer = DispatchSource.makeTimerSource(queue: syncQueue)
        timer.schedule(deadline: .now() + .seconds(1), repeating: .seconds(20), leeway: .seconds(4))
        timer.setEventHandler { [weak self] in
            self?.performSyncNow()
        }
        timer.resume()
        self.periodicTimer = timer
    }

    public func stop() {
        periodicTimer?.cancel()
        periodicTimer = nil
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        stopWatchers()
    }

    public func scheduleSync(delayMilliseconds: Int = 350) {
        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.performSyncNow()
        }
        debounceWorkItem = work
        syncQueue.asyncAfter(deadline: .now() + .milliseconds(delayMilliseconds), execute: work)
    }

    public func syncNow() {
        syncQueue.async { [weak self] in
            self?.performSyncNow()
        }
    }

    public func currentSyncDirectory() -> URL? {
        let settings = readOnMain { self.settingsProvider() }
        return ICloudSyncEngine.resolveSyncDirectory(customFolderPath: settings.customSyncFolderPath)
    }

    private func readOnMain<T>(_ block: () -> T) -> T {
        if Thread.isMainThread {
            return block()
        }
        return DispatchQueue.main.sync(execute: block)
    }

    private func performSyncNow() {
        let settings: ClipSettings = readOnMain { self.settingsProvider() }
        guard settings.iCloudSyncEnabled else {
            DispatchQueue.main.async { self.onStatusChange?(.disabled) }
            return
        }
        guard let syncDir = ICloudSyncEngine.resolveSyncDirectory(customFolderPath: settings.customSyncFolderPath) else {
            DispatchQueue.main.async { self.onStatusChange?(.unavailable) }
            return
        }

        if watchedDirectoryPath != syncDir.path {
            configureWatchers(for: syncDir)
        }

        DispatchQueue.main.async { self.onStatusChange?(.syncing) }

        let localSnapshot: ClipStoreSnapshot = readOnMain { self.snapshotProvider() }

        do {
            let outcome = try engine.synchronize(
                localSnapshot: localSnapshot,
                localStorage: storage,
                syncDirectory: syncDir,
                scope: settings.syncScope,
                maxBlobBytes: settings.maxSyncBlobBytes,
                historyLimit: settings.historyLimit,
                maxStorageBytes: settings.maxStorageBytes,
                autoExpireDays: settings.autoExpireDays
            )
            let syncedAt = Date()
            DispatchQueue.main.async {
                if outcome.changedLocally {
                    self.onRemoteMerge?(outcome.mergedSnapshot)
                }
                self.onStatusChange?(.synced(syncedAt))
            }
        } catch {
            let message = error.localizedDescription
            DispatchQueue.main.async {
                self.onStatusChange?(.error(message))
            }
        }
    }

    private func configureWatchers(for directory: URL? = nil) {
        stopWatchers()
        guard let syncDir = directory ?? currentSyncDirectory() else { return }
        watchedDirectoryPath = syncDir.path

        let subdirs = ["items", "categories", "tombstones"].map {
            syncDir.appendingPathComponent($0, isDirectory: true)
        }
        for dir in subdirs {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .delete],
                queue: syncQueue
            )
            source.setEventHandler { [weak self] in
                self?.scheduleSync(delayMilliseconds: 600)
            }
            source.setCancelHandler {
                close(fd)
            }
            source.resume()
            dirWatchers.append(source)
        }
    }

    private func stopWatchers() {
        for watcher in dirWatchers {
            watcher.cancel()
        }
        dirWatchers.removeAll()
        watchedDirectoryPath = nil
    }
}
