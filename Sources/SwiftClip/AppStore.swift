import AppKit
import Combine
import Foundation
import ServiceManagement
import SwiftClipCore

public enum EditorModal: Identifiable, Equatable {
    case newSnippet(preselectedCategoryID: UUID?)
    case editItem(ClipItem)
    case newCategory
    case editCategory(ClipCategory)

    public var id: String {
        switch self {
        case .newSnippet(let cid): return "new-snippet-\(cid?.uuidString ?? "none")"
        case .editItem(let item): return "edit-item-\(item.id.uuidString)"
        case .newCategory: return "new-category"
        case .editCategory(let cat): return "edit-category-\(cat.id.uuidString)"
        }
    }
}

@MainActor
public final class AppStore: ObservableObject {
    public let storage: ClipStorage
    public let deviceID: String
    public let monitor: ClipboardMonitor
    public let hotkeyManager: GlobalHotkeyManager
    public let syncCoordinator: SyncCoordinator
    public let updateChecker = AppUpdateChecker()

    @Published public private(set) var snapshot: ClipStoreSnapshot
    @Published public var settings: ClipSettings
    @Published public private(set) var syncStatus: SyncStatus = .disabled
    @Published public private(set) var updateStatus: AppUpdateStatus = .idle
    @Published public private(set) var availableRelease: AppRelease?
    @Published public var isMonitoringPaused: Bool = false {
        didSet { monitor.isPaused = isMonitoringPaused }
    }
    @Published public private(set) var hasAccessibilityPermission: Bool = PasteController.isAccessibilityTrusted()
    @Published public private(set) var pasteboardAccessState: PasteboardAccessState = PasteController.pasteboardAccessState()
    @Published public var focusGeneralTabToken: Int = 0

    // Panel UI State
    @Published public var searchQuery: String = "" {
        didSet { recomputeFilteredItems(keepSelectionIfPresent: true) }
    }
    @Published public var selectedFilter: CategoryFilter = .all {
        didSet { recomputeFilteredItems(keepSelectionIfPresent: false) }
    }
    @Published public var selectedKindFilter: ClipKind? = nil {
        didSet { recomputeFilteredItems(keepSelectionIfPresent: false) }
    }
    @Published public private(set) var filteredItems: [ClipItem] = []
    @Published public var selectedItemID: UUID?
    @Published public private(set) var keyboardScrollToken: Int = 0
    @Published public var quickTagItemID: UUID?
    @Published public var activeModal: EditorModal?
    @Published public var focusSearchToken: Int = 0
    @Published public private(set) var diskUsageBytes: Int64 = 0
    @Published public private(set) var storageBreakdown: ClipStorage.StorageBreakdown = ClipStorage.storageBreakdown(for: ClipStoreSnapshot())
    @Published public private(set) var lastCapturePulse: Date = .distantPast
    @Published public private(set) var pasteQueueIDs: [UUID] = []
    @Published public var isAutoQueueEnabled: Bool = false
    @Published public private(set) var ocrInFlightIDs: Set<UUID> = []
    @Published public private(set) var lastDeletedBatch: [ClipItem] = []

    public var canUndoDelete: Bool {
        !lastDeletedBatch.isEmpty
    }

    public var currentAppVersion: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func checkForUpdates(showAlertIfUpdateFound: Bool = true) {
        guard updateStatus != .checking else { return }
        updateStatus = .checking
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let release = try await self.updateChecker.checkLatestRelease()
                if let current = self.currentAppVersion,
                   AppUpdateChecker.isNewer(latest: release.version, current: current) {
                    self.availableRelease = release
                    self.updateStatus = .updateAvailable(release)
                    if showAlertIfUpdateFound {
                        self.onShowUpdateAlert?(release)
                    } else {
                        self.onShowFloatingToast?(self.l10n.updateAvailableToast(release.version), .info, 2.6)
                    }
                } else {
                    self.availableRelease = nil
                    self.updateStatus = .upToDate(latestVersion: release.version)
                    let display = self.currentAppVersion ?? release.version
                    self.onShowFloatingToast?(self.l10n.updateUpToDateToast(display), .success, 2.4)
                }
            } catch {
                self.updateStatus = .failed(self.l10n.updateCheckFailed)
                self.onShowFloatingToast?(self.l10n.updateCheckFailed, .warning, 2.6)
            }
        }
    }

    public func openReleasesPage() {
        NSWorkspace.shared.open(availableRelease?.releaseURL ?? AppUpdateChecker.releasesPageURL)
    }

    public var onRequestHidePanel: (() -> Void)?
    public var onRequestTogglePanel: (() -> Void)?
    public var onRequestOpenSettings: (() -> Void)?
    public var onShowFloatingToast: ((String, ToastStyle, TimeInterval) -> Void)?
    public var onShowUpdateAlert: ((AppRelease) -> Void)?

    private func showToast(_ message: String, style: ToastStyle = .success, duration: TimeInterval = 1.4) {
        onShowFloatingToast?(message, style, duration)
    }

    private var accessibilityPollTimer: Timer?
    private var appActiveObserver: NSObjectProtocol?
    private var saveWorkItem: DispatchWorkItem?
    private var lastClickedItemID: UUID?
    private var lastClickTimestamp: Date = .distantPast

    public init(storage: ClipStorage = ClipStorage()) {
        self.storage = storage
        let loadedSettings = storage.loadSettings()
        var initialSettings = loadedSettings
        if !ICloudSyncEngine.isICloudDriveAvailable() && initialSettings.customSyncFolderPath == nil {
            initialSettings.iCloudSyncEnabled = false
        }
        self.settings = initialSettings
        self.snapshot = storage.loadSnapshot()

        let defaultsKey = "dev.yinglongwu.swiftclip.deviceID"
        if let savedID = UserDefaults.standard.string(forKey: defaultsKey), !savedID.isEmpty {
            self.deviceID = savedID
        } else {
            let created = UUID().uuidString
            UserDefaults.standard.set(created, forKey: defaultsKey)
            self.deviceID = created
        }

        self.monitor = ClipboardMonitor(
            storage: storage,
            deviceID: deviceID,
            settingsProvider: { initialSettings }
        )
        self.hotkeyManager = GlobalHotkeyManager()
        self.syncCoordinator = SyncCoordinator(
            deviceID: deviceID,
            storage: storage,
            snapshotProvider: { ClipStoreSnapshot() },
            settingsProvider: { initialSettings }
        )

        self.monitor.settingsProvider = { [weak self] in
            MainActor.assumeIsolated {
                self?.settings ?? ClipSettings()
            }
        }
        self.syncCoordinator.snapshotProvider = { [weak self] in
            MainActor.assumeIsolated {
                self?.snapshot ?? ClipStoreSnapshot()
            }
        }
        self.syncCoordinator.settingsProvider = { [weak self] in
            MainActor.assumeIsolated {
                self?.settings ?? ClipSettings()
            }
        }

        self.monitor.onCapture = { [weak self] captured in
            Task { @MainActor in
                self?.handleCapturedItem(captured)
            }
        }
        self.syncCoordinator.onStatusChange = { [weak self] status in
            Task { @MainActor in
                self?.syncStatus = status
            }
        }
        self.syncCoordinator.onRemoteMerge = { [weak self] merged in
            Task { @MainActor in
                self?.applyRemoteMergedSnapshot(merged)
            }
        }

        self.recomputeFilteredItems(keepSelectionIfPresent: false)
        self.refreshDiskUsage()
        self.startRuntimeServices()
    }

    private func startRuntimeServices() {
        monitor.start()
        registerConfiguredHotkey()
        if settings.iCloudSyncEnabled {
            syncCoordinator.start()
        } else {
            syncStatus = ICloudSyncEngine.isICloudDriveAvailable() ? .disabled : .unavailable
        }
        startAccessibilityMonitor()
        writeRuntimeStatusFile()
    }

    // MARK: - Localization & Lookups

    public var l10n: L10n {
        L10n(languageMode: settings.languageMode)
    }

    public var categories: [ClipCategory] {
        snapshot.categories.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.createdAt < rhs.createdAt
        }
    }

    public var categoriesByID: [UUID: ClipCategory] {
        Dictionary(uniqueKeysWithValues: snapshot.categories.map { ($0.id, $0) })
    }

    public var selectedItem: ClipItem? {
        guard let id = selectedItemID else { return filteredItems.first }
        return filteredItems.first(where: { $0.id == id }) ?? filteredItems.first
    }

    public var favoriteCount: Int {
        snapshot.items.filter(\.isInFavoritesBucket).count
    }

    public func itemCount(for categoryID: UUID) -> Int {
        snapshot.items.filter { $0.primaryCategoryID == categoryID }.count
    }

    // MARK: - Hotkey & Accessibility

    @discardableResult
    public func registerConfiguredHotkey() -> Bool {
        let primaryOK = hotkeyManager.register(slot: .togglePanel, config: settings.hotkey) { [weak self] in
            Task { @MainActor in
                self?.onRequestTogglePanel?()
            }
        }
        _ = hotkeyManager.register(slot: .pasteNextQueue, config: settings.queuePasteHotkey) { [weak self] in
            Task { @MainActor in
                self?.pasteNextInQueue()
            }
        }
        return primaryOK
    }

    private func startAccessibilityMonitor() {
        accessibilityPollTimer?.invalidate()
        accessibilityPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibilityPermission()
            }
        }
        if let appActiveObserver {
            NotificationCenter.default.removeObserver(appActiveObserver)
        }
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibilityPermission()
            }
        }
    }

    public func refreshAccessibilityPermission() {
        let trusted = PasteController.isAccessibilityTrusted()
        let pbState = PasteController.pasteboardAccessState()
        var changed = false
        if hasAccessibilityPermission != trusted {
            hasAccessibilityPermission = trusted
            changed = true
        }
        if pasteboardAccessState != pbState {
            pasteboardAccessState = pbState
            changed = true
        }
        if changed {
            writeRuntimeStatusFile()
        }
    }

    public func openAccessibilitySettings() {
        PasteController.openAccessibilitySettings()
    }

    public func openPasteboardSettings() {
        PasteController.openPasteboardSettings()
    }

    public func revealAppInFinder() {
        PasteController.revealAppInFinder()
    }

    private func writeRuntimeStatusFile() {
        let info: [String: Any] = [
            "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
            "pid": Int(ProcessInfo.processInfo.processIdentifier),
            "accessibilityTrusted": hasAccessibilityPermission,
            "clickToPasteMode": settings.clickToPasteMode.rawValue,
            "autoPasteEnabled": settings.autoPasteEnabled,
            "hotkey": settings.hotkey.displayString,
            "updatedAt": ISO8601DateFormatter().string(from: Date())
        ]
        let url = storage.baseDirectory.appendingPathComponent("runtime-status.json")
        if let data = try? JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url, options: .atomic)
        }
    }

    public func requestAccessibilityAccess() {
        PasteController.requestAccessibilityPermission()
    }

    // MARK: - Panel Preparation & Navigation

    public func preparePanelForShow() {
        refreshAccessibilityPermission()
        searchQuery = ""
        quickTagItemID = nil
        activeModal = nil
        lastClickedItemID = nil
        lastClickTimestamp = .distantPast
        recomputeFilteredItems(keepSelectionIfPresent: false)
        focusSearchToken &+= 1
    }

    public func handleRowClick(item: ClipItem, eventClickCount: Int) {
        if settings.clickToPasteMode == .singleClick {
            selectedItemID = item.id
            activateItem(item, forcePlainText: false, copyOnly: false)
            return
        }

        let now = Date()
        let doubleClickWindow = max(0.45, NSEvent.doubleClickInterval)
        let isRapidSecondClick = (lastClickedItemID == item.id) && (now.timeIntervalSince(lastClickTimestamp) <= doubleClickWindow)

        if eventClickCount >= 2 || isRapidSecondClick {
            lastClickedItemID = nil
            lastClickTimestamp = .distantPast
            selectedItemID = item.id
            activateItem(item, forcePlainText: false, copyOnly: false)
        } else {
            lastClickedItemID = item.id
            lastClickTimestamp = now
            selectedItemID = item.id
            if quickTagItemID != nil && quickTagItemID != item.id {
                quickTagItemID = nil
            }
        }
    }

    public func recomputeFilteredItems(keepSelectionIfPresent: Bool) {
        let next = FuzzySearchEngine.filter(
            items: snapshot.items,
            query: searchQuery,
            filter: selectedFilter,
            kindFilter: selectedKindFilter,
            categoriesByID: categoriesByID,
            l10n: l10n
        )
        filteredItems = next
        storageBreakdown = ClipStorage.storageBreakdown(for: snapshot)

        if keepSelectionIfPresent, let currentID = selectedItemID, next.contains(where: { $0.id == currentID }) {
            return
        }
        selectedItemID = next.first?.id
    }

    public func selectNext() {
        guard !filteredItems.isEmpty else { return }
        guard let currentID = selectedItemID,
              let idx = filteredItems.firstIndex(where: { $0.id == currentID }) else {
            selectedItemID = filteredItems.first?.id
            keyboardScrollToken &+= 1
            return
        }
        let nextIdx = (idx + 1) % filteredItems.count
        selectedItemID = filteredItems[nextIdx].id
        keyboardScrollToken &+= 1
    }

    public func selectPrevious() {
        guard !filteredItems.isEmpty else { return }
        guard let currentID = selectedItemID,
              let idx = filteredItems.firstIndex(where: { $0.id == currentID }) else {
            selectedItemID = filteredItems.last?.id
            keyboardScrollToken &+= 1
            return
        }
        let prevIdx = (idx - 1 + filteredItems.count) % filteredItems.count
        selectedItemID = filteredItems[prevIdx].id
        keyboardScrollToken &+= 1
    }

    public func cycleFilter(forward: Bool) {
        var filters: [CategoryFilter] = [.all, .favorites]
        filters.append(contentsOf: categories.map { .category($0.id) })
        guard let currentIdx = filters.firstIndex(of: selectedFilter) else {
            selectedFilter = .all
            return
        }
        let nextIdx = forward
            ? (currentIdx + 1) % filters.count
            : (currentIdx - 1 + filters.count) % filters.count
        selectedFilter = filters[nextIdx]
    }

    // MARK: - Clipboard Capture & Pasting

    private func handleCapturedItem(_ captured: ClipItem) {
        let saved = ClipStorage.upsertCapturedItem(
            captured,
            into: &snapshot,
            historyLimit: settings.historyLimit,
            maxStorageBytes: settings.maxStorageBytes,
            autoExpireDays: settings.autoExpireDays
        )
        lastCapturePulse = Date()
        if isAutoQueueEnabled && !pasteQueueIDs.contains(saved.id) {
            pasteQueueIDs.append(saved.id)
        }
        persistAndScheduleSync(runBlobGC: true)
        recomputeFilteredItems(keepSelectionIfPresent: true)
        scheduleOCRIfNeeded(for: saved)
    }

    public func scheduleOCRIfNeeded(for item: ClipItem) {
        guard settings.enableImageOCR,
              item.kind == .image,
              let hash = item.imageBlobHash,
              (item.ocrText == nil || item.ocrText?.isEmpty == true),
              !ocrInFlightIDs.contains(item.id) else {
            return
        }
        let blobURL = storage.blobURL(for: hash)
        guard FileManager.default.fileExists(atPath: blobURL.path) else { return }
        ocrInFlightIDs.insert(item.id)
        let itemID = item.id
        ImageOCREngine.recognizeText(at: blobURL) { [weak self] recognized in
            Task { @MainActor in
                guard let self else { return }
                self.ocrInFlightIDs.remove(itemID)
                guard let recognized, !recognized.isEmpty,
                      let idx = self.snapshot.items.firstIndex(where: { $0.id == itemID }) else {
                    return
                }
                self.snapshot.items[idx].ocrText = recognized
                self.snapshot.items[idx].updatedAt = Date()
                self.persistAndScheduleSync()
                self.recomputeFilteredItems(keepSelectionIfPresent: true)
            }
        }
    }

    public func copyOCRText(for item: ClipItem, autoPaste: Bool = false) {
        guard let ocr = item.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty else {
            scheduleOCRIfNeeded(for: item)
            return
        }
        let changeCount = PasteController.writePlainTextToPasteboard(ocr)
        monitor.suppressNextChangeCount(changeCount)
        onRequestHidePanel?()
        if autoPaste && settings.autoPasteEnabled && PasteController.isAccessibilityTrusted() {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(40)) {
                PasteController.synthesizeCommandV()
            }
        } else {
            showToast(l10n.ocrCopiedToast)
        }
    }

    public func activateItem(
        _ item: ClipItem,
        forcePlainText: Bool = false,
        copyOnly: Bool = false
    ) {
        let usePlainText = forcePlainText || settings.pastePlainTextByDefault
        var expandedOverride: String?
        if settings.expandSnippetTemplates,
           let raw = item.text,
           SnippetTemplateEngine.containsTemplateTokens(raw) {
            let locale = l10n.isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US")
            expandedOverride = SnippetTemplateEngine.expand(raw, locale: locale)
        }

        let changeCount = PasteController.writeToPasteboard(
            item: item,
            storage: storage,
            asPlainText: usePlainText,
            textOverride: expandedOverride
        )
        monitor.suppressNextChangeCount(changeCount)

        // Bump usage metadata
        if let idx = snapshot.items.firstIndex(where: { $0.id == item.id }) {
            let now = Date()
            snapshot.items[idx].lastUsedAt = now
            snapshot.items[idx].updatedAt = now
            snapshot.items[idx].useCount += 1
            let moved = snapshot.items.remove(at: idx)
            snapshot.items.insert(moved, at: 0)
            persistAndScheduleSync()
            recomputeFilteredItems(keepSelectionIfPresent: false)
        }

        let canAutoPaste = !copyOnly && settings.autoPasteEnabled && PasteController.isAccessibilityTrusted()
        onRequestHidePanel?()

        if canAutoPaste {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(80)) {
                PasteController.synthesizeCommandV()
            }
        } else {
            let message: String
            if !copyOnly && settings.autoPasteEnabled && !PasteController.isAccessibilityTrusted() {
                message = l10n.accessibilityHintToast
                showToast(message, style: .warning, duration: 2.2)
            } else {
                message = usePlainText ? l10n.plainCopiedToast : l10n.copiedToast
                showToast(message)
            }
        }
    }

    public func typeItemDirectly(_ item: ClipItem) {
        guard let raw = item.text, !raw.isEmpty else {
            activateItem(item, forcePlainText: true, copyOnly: false)
            return
        }
        let textToType: String
        if settings.expandSnippetTemplates && SnippetTemplateEngine.containsTemplateTokens(raw) {
            let locale = l10n.isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US")
            textToType = SnippetTemplateEngine.expand(raw, locale: locale)
        } else {
            textToType = raw
        }

        // Bump usage metadata
        if let idx = snapshot.items.firstIndex(where: { $0.id == item.id }) {
            let now = Date()
            snapshot.items[idx].lastUsedAt = now
            snapshot.items[idx].updatedAt = now
            snapshot.items[idx].useCount += 1
            let moved = snapshot.items.remove(at: idx)
            snapshot.items.insert(moved, at: 0)
            persistAndScheduleSync()
            recomputeFilteredItems(keepSelectionIfPresent: false)
        }

        onRequestHidePanel?()

        if PasteController.isAccessibilityTrusted() {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(70)) {
                PasteController.synthesizeUnicodeTyping(textToType)
            }
        } else {
            let changeCount = PasteController.writePlainTextToPasteboard(textToType)
            monitor.suppressNextChangeCount(changeCount)
            showToast(l10n.accessibilityHintToast, style: .warning, duration: 2.2)
        }
    }

    public func typeSelectedDirectly() {
        guard let item = selectedItem else { return }
        typeItemDirectly(item)
    }

    public func pasteTransformed(item: ClipItem, action: TextTransformAction) {
        guard let raw = item.text, let transformed = TextTransformEngine.apply(action, to: raw) else { return }
        let changeCount = PasteController.writePlainTextToPasteboard(transformed)
        monitor.suppressNextChangeCount(changeCount)
        onRequestHidePanel?()

        if settings.autoPasteEnabled && PasteController.isAccessibilityTrusted() {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(40)) {
                PasteController.synthesizeCommandV()
            }
        } else {
            showToast(l10n.plainCopiedToast)
        }
    }

    // MARK: - Sequential Paste Queue (FIFO)

    public func queuePosition(for itemID: UUID) -> Int? {
        guard let idx = pasteQueueIDs.firstIndex(of: itemID) else { return nil }
        return idx + 1
    }

    public func toggleQueueMembership(itemID: UUID) {
        if let idx = pasteQueueIDs.firstIndex(of: itemID) {
            pasteQueueIDs.remove(at: idx)
        } else {
            pasteQueueIDs.append(itemID)
            showToast(l10n.queueEnqueuedToast(pasteQueueIDs.count))
        }
    }

    public func toggleQueueSelected() {
        guard let item = selectedItem else { return }
        toggleQueueMembership(itemID: item.id)
    }

    public func clearQueue() {
        pasteQueueIDs.removeAll()
        isAutoQueueEnabled = false
    }

    public func pasteNextInQueue() {
        // Skip IDs that may have been deleted
        while let nextID = pasteQueueIDs.first {
            pasteQueueIDs.removeFirst()
            if let item = snapshot.items.first(where: { $0.id == nextID }) {
                let remaining = pasteQueueIDs.count
                activateItem(item, forcePlainText: false, copyOnly: false)
                if settings.autoPasteEnabled && PasteController.isAccessibilityTrusted() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(90)) { [weak self] in
                        guard let self else { return }
                        self.showToast(self.l10n.queuePastedRemainingToast(remaining))
                    }
                }
                return
            }
        }
        showToast(l10n.queueEmptyToast, style: .info)
    }

    public func runAutoCleanupNow() {
        let evicted = ClipStorage.pruneHistory(
            in: &snapshot,
            limit: settings.historyLimit,
            maxStorageBytes: settings.maxStorageBytes,
            autoExpireDays: settings.autoExpireDays
        )
        if evicted > 0 {
            persistAndScheduleSync(runBlobGC: true)
            recomputeFilteredItems(keepSelectionIfPresent: true)
        } else {
            let referenced = Set(snapshot.items.flatMap(\.referencedBlobHashes))
            storage.removeOrphanedBlobs(referencedHashes: referenced)
            refreshDiskUsage()
        }
    }

    public func pasteSelected(forcePlainText: Bool = false, copyOnly: Bool = false) {
        guard let item = selectedItem else { return }
        activateItem(item, forcePlainText: forcePlainText, copyOnly: copyOnly)
    }

    public func pasteAtIndex(_ index: Int, forcePlainText: Bool = false) {
        guard index >= 0, index < filteredItems.count else { return }
        activateItem(filteredItems[index], forcePlainText: forcePlainText)
    }

    // MARK: - Item Curation (Favorites, Categories, Snippets, Editing)

    public func toggleFavorite(itemID: UUID) {
        guard let idx = snapshot.items.firstIndex(where: { $0.id == itemID }) else { return }
        if snapshot.items[idx].isInFavoritesBucket {
            snapshot.items[idx].moveToUncategorized()
        } else {
            snapshot.items[idx].moveToFavorites()
            showToast(l10n.favoritedToast())
        }
        if quickTagItemID == itemID {
            quickTagItemID = nil
        }
        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func toggleFavoriteSelected() {
        guard let item = selectedItem else { return }
        toggleFavorite(itemID: item.id)
    }

    public func toggleCategory(itemID: UUID, categoryID: UUID) {
        guard let idx = snapshot.items.firstIndex(where: { $0.id == itemID }) else { return }
        if snapshot.items[idx].primaryCategoryID == categoryID {
            snapshot.items[idx].moveToUncategorized()
        } else {
            snapshot.items[idx].moveToCategory(categoryID)
            if let cat = categoriesByID[categoryID] {
                showToast(l10n.categorizedToast(cat.localizedName(using: l10n)))
            }
        }
        if quickTagItemID == itemID {
            quickTagItemID = nil
        }
        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func assignCategory(itemID: UUID, categoryID: UUID) {
        guard let idx = snapshot.items.firstIndex(where: { $0.id == itemID }) else { return }
        if snapshot.items[idx].primaryCategoryID != categoryID || snapshot.items[idx].isFavorite {
            snapshot.items[idx].moveToCategory(categoryID)
            persistAndScheduleSync()
            recomputeFilteredItems(keepSelectionIfPresent: true)
        }
        if let cat = categoriesByID[categoryID] {
            showToast(l10n.categorizedToast(cat.localizedName(using: l10n)))
        }
    }

    public func markFavorite(itemID: UUID) {
        guard let idx = snapshot.items.firstIndex(where: { $0.id == itemID }) else { return }
        if !snapshot.items[idx].isInFavoritesBucket {
            snapshot.items[idx].moveToFavorites()
            persistAndScheduleSync()
            recomputeFilteredItems(keepSelectionIfPresent: true)
        }
        showToast(l10n.favoritedToast())
    }

    public func moveItemToUncategorized(itemID: UUID) {
        guard let idx = snapshot.items.firstIndex(where: { $0.id == itemID }) else { return }
        snapshot.items[idx].moveToUncategorized()
        if quickTagItemID == itemID {
            quickTagItemID = nil
        }
        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func toggleQuickTagForSelected() {
        guard let item = selectedItem else { return }
        if quickTagItemID == item.id {
            quickTagItemID = nil
        } else {
            quickTagItemID = item.id
        }
    }

    public func toggleQuickTagCategoryAtIndex(_ index: Int) -> Bool {
        guard let itemID = quickTagItemID else { return false }
        let cats = categories
        guard index >= 0, index < cats.count else { return false }
        toggleCategory(itemID: itemID, categoryID: cats[index].id)
        return true
    }

    public func createManualSnippet(
        title: String,
        content: String,
        isFavorite: Bool,
        categoryIDs: [UUID]
    ) {
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let classified = ContentClassifier.classifyText(content, hasRichData: false)
        let now = Date()

        var item = ClipItem(
            contentHash: ContentClassifier.sha256Hex("txt:\(content)"),
            kind: classified.kind,
            text: content,
            title: trimmedTitle.isEmpty ? nil : trimmedTitle,
            byteSize: content.utf8.count,
            colorHex: classified.colorHex,
            sourceAppName: nil,
            sourceBundleID: nil,
            isFavorite: isFavorite,
            categoryIDs: categoryIDs,
            createdAt: now,
            lastUsedAt: now,
            updatedAt: now,
            useCount: 1,
            originDeviceID: deviceID
        )
        item.normalizeExclusiveBucket()

        if let existingIdx = snapshot.items.firstIndex(where: { $0.contentHash == item.contentHash }) {
            snapshot.items[existingIdx].title = item.title ?? snapshot.items[existingIdx].title
            snapshot.items[existingIdx].isFavorite = item.isFavorite
            snapshot.items[existingIdx].categoryIDs = item.categoryIDs
            snapshot.items[existingIdx].normalizeExclusiveBucket()
            snapshot.items[existingIdx].lastUsedAt = now
            snapshot.items[existingIdx].updatedAt = now
            let moved = snapshot.items.remove(at: existingIdx)
            snapshot.items.insert(moved, at: 0)
            selectedItemID = moved.id
        } else {
            snapshot.items.insert(item, at: 0)
            selectedItemID = item.id
        }

        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func updateItem(
        id: UUID,
        title: String,
        content: String?,
        isFavorite: Bool,
        categoryIDs: [UUID]
    ) {
        guard let idx = snapshot.items.firstIndex(where: { $0.id == id }) else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        snapshot.items[idx].title = trimmedTitle.isEmpty ? nil : trimmedTitle
        snapshot.items[idx].isFavorite = isFavorite
        snapshot.items[idx].categoryIDs = categoryIDs
        snapshot.items[idx].normalizeExclusiveBucket()

        if let content, snapshot.items[idx].kind != .image && snapshot.items[idx].kind != .file {
            let classified = ContentClassifier.classifyText(content, hasRichData: snapshot.items[idx].richDataBlobHash != nil)
            snapshot.items[idx].text = content
            snapshot.items[idx].kind = classified.kind
            snapshot.items[idx].colorHex = classified.colorHex
            snapshot.items[idx].contentHash = ContentClassifier.sha256Hex("txt:\(content)")
            snapshot.items[idx].byteSize = content.utf8.count
        }
        snapshot.items[idx].updatedAt = Date()
        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func deleteItem(id: UUID) {
        let prevIndex = filteredItems.firstIndex(where: { $0.id == id })
        if let existing = snapshot.items.first(where: { $0.id == id }) {
            lastDeletedBatch = [existing]
        }
        guard ClipStorage.deleteItem(id: id, in: &snapshot) else { return }
        persistAndScheduleSync(runBlobGC: true)
        recomputeFilteredItems(keepSelectionIfPresent: false)
        if let prevIndex, !filteredItems.isEmpty {
            let targetIndex = min(prevIndex, filteredItems.count - 1)
            selectedItemID = filteredItems[targetIndex].id
        }
    }

    public func deleteSelected() {
        guard let item = selectedItem else { return }
        deleteItem(id: item.id)
    }

    public func clearUnfavoritedHistory() {
        let removed = ClipStorage.clearUncuratedHistory(in: &snapshot)
        let protectedCount = snapshot.items.filter(\.isCurated).count
        if !removed.isEmpty {
            lastDeletedBatch = removed
            persistAndScheduleSync(runBlobGC: true)
            recomputeFilteredItems(keepSelectionIfPresent: false)
        }
        showToast(l10n.clearedHistoryToast(removed: removed.count, protected: protectedCount))
    }

    public func clearNonFavorited(inCategory categoryID: UUID) {
        let removed = ClipStorage.clearNonFavoritedInCategory(categoryID: categoryID, in: &snapshot)
        let protectedCount = snapshot.items.filter { $0.categoryIDs.contains(categoryID) && $0.isFavorite }.count
        if !removed.isEmpty {
            lastDeletedBatch = removed
            persistAndScheduleSync(runBlobGC: true)
            recomputeFilteredItems(keepSelectionIfPresent: false)
        }
        showToast(l10n.clearedHistoryToast(removed: removed.count, protected: protectedCount))
    }

    public func clearCurrentFilterKeepingFavorites() {
        switch selectedFilter {
        case .category(let catID):
            clearNonFavorited(inCategory: catID)
        case .all, .favorites:
            clearUnfavoritedHistory()
        }
    }

    public func undoLastDelete() {
        guard !lastDeletedBatch.isEmpty else { return }
        let itemsToRestore = lastDeletedBatch
        lastDeletedBatch = []
        ClipStorage.restoreClearedItems(itemsToRestore, into: &snapshot)
        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
        showToast(l10n.restoredHistoryToast(itemsToRestore.count))
    }

    public func openSelectedTarget() {
        guard let item = selectedItem else { return }
        switch item.kind {
        case .link:
            if let raw = item.text?.trimmingCharacters(in: .whitespacesAndNewlines),
               let url = URL(string: raw) {
                NSWorkspace.shared.open(url)
                onRequestHidePanel?()
            }
        case .file:
            let urls = item.filePaths.map { URL(fileURLWithPath: $0) }
            if !urls.isEmpty {
                NSWorkspace.shared.activateFileViewerSelecting(urls)
                onRequestHidePanel?()
            }
        default:
            break
        }
    }

    // MARK: - Category CRUD

    public func createCategory(name: String, symbolName: String, color: ClipCategoryColor) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let nextOrder = (snapshot.categories.map(\.sortOrder).max() ?? -1) + 1
        let now = Date()
        let category = ClipCategory(
            name: trimmed,
            builtInKey: nil,
            isCustomRenamed: true,
            symbolName: symbolName,
            color: color,
            sortOrder: nextOrder,
            createdAt: now,
            updatedAt: now
        )
        snapshot.categories.append(category)
        snapshot.deletedCategoryIDs.removeValue(forKey: category.id)
        persistAndScheduleSync()
        selectedFilter = .category(category.id)
    }

    public func updateCategory(id: UUID, name: String, symbolName: String, color: ClipCategoryColor) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = snapshot.categories.firstIndex(where: { $0.id == id }) else { return }
        let existingDisplay = snapshot.categories[idx].localizedName(using: l10n)
        if trimmed != existingDisplay {
            snapshot.categories[idx].name = trimmed
            snapshot.categories[idx].isCustomRenamed = true
        }
        snapshot.categories[idx].symbolName = symbolName
        snapshot.categories[idx].color = color
        snapshot.categories[idx].updatedAt = Date()
        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func deleteCategory(id: UUID) {
        guard ClipStorage.deleteCategory(id: id, in: &snapshot) else { return }
        if selectedFilter == .category(id) {
            selectedFilter = .all
        }
        persistAndScheduleSync()
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func moveCategory(id: UUID, direction: Int) {
        var ordered = categories
        guard let idx = ordered.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0, target < ordered.count else { return }
        ordered.swapAt(idx, target)
        let now = Date()
        for (i, var cat) in ordered.enumerated() {
            cat.sortOrder = i
            cat.updatedAt = now
            ordered[i] = cat
        }
        snapshot.categories = ordered
        persistAndScheduleSync()
    }

    // MARK: - Settings Updates

    public func updateSettings(_ mutate: (inout ClipSettings) -> Void) {
        let oldSettings = settings
        var updated = settings
        mutate(&updated)
        settings = updated
        storage.saveSettings(updated)

        if updated.hotkey != oldSettings.hotkey || updated.queuePasteHotkey != oldSettings.queuePasteHotkey {
            _ = registerConfiguredHotkey()
        }
        if updated.historyLimit != oldSettings.historyLimit
            || updated.maxStorageBytes != oldSettings.maxStorageBytes
            || updated.autoExpireDays != oldSettings.autoExpireDays {
            ClipStorage.pruneHistory(
                in: &snapshot,
                limit: updated.historyLimit,
                maxStorageBytes: updated.maxStorageBytes,
                autoExpireDays: updated.autoExpireDays
            )
            persistAndScheduleSync(runBlobGC: true)
        }
        if updated.launchAtLogin != oldSettings.launchAtLogin {
            applyLaunchAtLogin(enabled: updated.launchAtLogin)
        }
        if updated.iCloudSyncEnabled != oldSettings.iCloudSyncEnabled
            || updated.syncScope != oldSettings.syncScope
            || updated.customSyncFolderPath != oldSettings.customSyncFolderPath {
            if updated.iCloudSyncEnabled {
                syncCoordinator.start()
                syncCoordinator.syncNow()
            } else {
                syncCoordinator.stop()
                syncStatus = .disabled
            }
        }
        recomputeFilteredItems(keepSelectionIfPresent: true)
    }

    public func triggerManualSync() {
        syncCoordinator.syncNow()
    }

    public func revealSyncFolderInFinder() {
        guard let url = ICloudSyncEngine.resolveSyncDirectory(customFolderPath: settings.customSyncFolderPath) else {
            return
        }
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    private func applyLaunchAtLogin(enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Ad-hoc builds launched outside /Applications may reject SMAppService; keep preference non-fatal.
            }
        }
    }

    // MARK: - Persistence & Sync Bridging

    private func applyRemoteMergedSnapshot(_ merged: ClipStoreSnapshot) {
        snapshot = merged
        storage.saveSnapshot(merged)
        recomputeFilteredItems(keepSelectionIfPresent: true)
        refreshDiskUsage()
    }

    private func persistAndScheduleSync(runBlobGC: Bool = false) {
        let currentSnapshot = snapshot
        let storage = self.storage
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            storage.saveSnapshot(currentSnapshot)
            if runBlobGC {
                let referenced = Set(currentSnapshot.items.flatMap(\.referencedBlobHashes))
                storage.removeOrphanedBlobs(referencedHashes: referenced)
            }
            let bytes = storage.totalDiskUsageBytes()
            Task { @MainActor in
                self?.diskUsageBytes = bytes
            }
        }
        saveWorkItem = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .milliseconds(80), execute: work)

        if settings.iCloudSyncEnabled {
            syncCoordinator.scheduleSync(delayMilliseconds: 350)
        }
    }

    public func refreshDiskUsage() {
        let storage = self.storage
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let bytes = storage.totalDiskUsageBytes()
            Task { @MainActor in
                self?.diskUsageBytes = bytes
            }
        }
    }
}
