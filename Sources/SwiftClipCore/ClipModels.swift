import Foundation

public enum ClipKind: String, Codable, Hashable, Sendable, CaseIterable {
    case text
    case richText
    case link
    case color
    case image
    case file
}

public enum ClipCategoryColor: String, Codable, Hashable, Sendable, CaseIterable {
    case blue
    case indigo
    case purple
    case pink
    case red
    case orange
    case amber
    case green
    case teal
    case graphite
}

public struct ClipCategory: Identifiable, Codable, Hashable, Sendable {
    public static let workID = UUID(uuidString: "11111111-1111-4111-8111-111111111101")!
    public static let lifeID = UUID(uuidString: "11111111-1111-4111-8111-111111111102")!
    public static let personalID = UUID(uuidString: "11111111-1111-4111-8111-111111111103")!

    public static let curatedSymbols: [String] = [
        "briefcase.fill",
        "leaf.fill",
        "person.fill",
        "star.fill",
        "bookmark.fill",
        "terminal.fill",
        "chevron.left.forwardslash.chevron.right",
        "doc.text.fill",
        "link",
        "lightbulb.fill",
        "heart.fill",
        "bolt.fill",
        "folder.fill",
        "tag.fill",
        "tray.full.fill",
        "sparkles"
    ]

    public var id: UUID
    public var name: String
    public var builtInKey: String?
    public var isCustomRenamed: Bool
    public var symbolName: String
    public var color: ClipCategoryColor
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        builtInKey: String? = nil,
        isCustomRenamed: Bool = false,
        symbolName: String = "tag.fill",
        color: ClipCategoryColor = .blue,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.builtInKey = builtInKey
        self.isCustomRenamed = isCustomRenamed
        self.symbolName = symbolName
        self.color = color
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public static func defaults(now: Date = Date()) -> [ClipCategory] {
        [
            ClipCategory(
                id: workID,
                name: "Work",
                builtInKey: "work",
                isCustomRenamed: false,
                symbolName: "briefcase.fill",
                color: .blue,
                sortOrder: 0,
                createdAt: now,
                updatedAt: now
            ),
            ClipCategory(
                id: lifeID,
                name: "Life",
                builtInKey: "life",
                isCustomRenamed: false,
                symbolName: "leaf.fill",
                color: .green,
                sortOrder: 1,
                createdAt: now,
                updatedAt: now
            ),
            ClipCategory(
                id: personalID,
                name: "Personal",
                builtInKey: "personal",
                isCustomRenamed: false,
                symbolName: "person.fill",
                color: .purple,
                sortOrder: 2,
                createdAt: now,
                updatedAt: now
            )
        ]
    }

    public func localizedName(using l10n: L10n) -> String {
        if !isCustomRenamed, let key = builtInKey {
            switch key {
            case "work": return l10n.categoryWork
            case "life": return l10n.categoryLife
            case "personal": return l10n.categoryPersonal
            default: break
            }
        }
        return name
    }
}

public struct ClipItem: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var contentHash: String
    public var kind: ClipKind
    public var text: String?
    public var title: String?
    public var richDataBlobHash: String?
    public var htmlBlobHash: String?
    public var imageBlobHash: String?
    public var imageWidth: Int?
    public var imageHeight: Int?
    public var ocrText: String?
    public var byteSize: Int
    public var filePaths: [String]
    public var colorHex: String?
    public var sourceAppName: String?
    public var sourceBundleID: String?
    public var isFavorite: Bool
    public var categoryIDs: [UUID]
    public var createdAt: Date
    public var lastUsedAt: Date
    public var updatedAt: Date
    public var useCount: Int
    public var originDeviceID: String

    public init(
        id: UUID = UUID(),
        contentHash: String,
        kind: ClipKind,
        text: String? = nil,
        title: String? = nil,
        richDataBlobHash: String? = nil,
        htmlBlobHash: String? = nil,
        imageBlobHash: String? = nil,
        imageWidth: Int? = nil,
        imageHeight: Int? = nil,
        ocrText: String? = nil,
        byteSize: Int = 0,
        filePaths: [String] = [],
        colorHex: String? = nil,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        isFavorite: Bool = false,
        categoryIDs: [UUID] = [],
        createdAt: Date = Date(),
        lastUsedAt: Date = Date(),
        updatedAt: Date = Date(),
        useCount: Int = 1,
        originDeviceID: String = "local"
    ) {
        self.id = id
        self.contentHash = contentHash
        self.kind = kind
        self.text = text
        self.title = title
        self.richDataBlobHash = richDataBlobHash
        self.htmlBlobHash = htmlBlobHash
        self.imageBlobHash = imageBlobHash
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.ocrText = ocrText
        self.byteSize = byteSize
        self.filePaths = filePaths
        self.colorHex = colorHex
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.isFavorite = isFavorite
        self.categoryIDs = categoryIDs
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.updatedAt = updatedAt
        self.useCount = useCount
        self.originDeviceID = originDeviceID
    }

    public var primaryCategoryID: UUID? {
        categoryIDs.first
    }

    /// True when this item lives in the exclusive "Favorites" bucket (not inside a specific category folder).
    public var isInFavoritesBucket: Bool {
        isFavorite && categoryIDs.isEmpty
    }

    /// Both Favorites and Categorized items are curated and permanently protected from automatic deletion.
    public var isCurated: Bool {
        isFavorite || !categoryIDs.isEmpty
    }

    /// Enforces exclusive single-bucket ownership:
    /// an item lives in at most one category folder, OR in Favorites, OR in uncategorized history.
    public mutating func normalizeExclusiveBucket() {
        if let firstCategory = categoryIDs.first {
            categoryIDs = [firstCategory]
            isFavorite = false
        }
    }

    public mutating func moveToCategory(_ categoryID: UUID, now: Date = Date()) {
        categoryIDs = [categoryID]
        isFavorite = false
        updatedAt = now
    }

    public mutating func moveToFavorites(now: Date = Date()) {
        categoryIDs = []
        isFavorite = true
        updatedAt = now
    }

    public mutating func moveToUncategorized(now: Date = Date()) {
        categoryIDs = []
        isFavorite = false
        updatedAt = now
    }

    public var referencedBlobHashes: [String] {
        [richDataBlobHash, htmlBlobHash, imageBlobHash].compactMap { $0 }
    }

    public var displayTitle: String {
        if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return title
        }
        switch kind {
        case .image:
            if let w = imageWidth, let h = imageHeight {
                return "Image \(w)×\(h)"
            }
            return "Image"
        case .file:
            if filePaths.count == 1, let first = filePaths.first {
                return URL(fileURLWithPath: first).lastPathComponent
            }
            if let first = filePaths.first {
                let firstName = URL(fileURLWithPath: first).lastPathComponent
                return "\(firstName) (+\(filePaths.count - 1))"
            }
            return "Files"
        case .color:
            return colorHex ?? ContentClassifier.condensedPreview(text ?? "")
        case .link, .text, .richText:
            return ContentClassifier.condensedPreview(text ?? "")
        }
    }

    public var secondarySnippet: String? {
        if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            if let text, !text.isEmpty {
                return ContentClassifier.condensedPreview(text, maxLength: 120)
            }
        }
        switch kind {
        case .file:
            return filePaths.first
        case .image:
            let sizeStr = ByteCountFormatter.string(fromByteCount: Int64(byteSize), countStyle: .file)
            if let ocr = ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty {
                return "\(sizeStr) · \(ContentClassifier.condensedPreview(ocr, maxLength: 60))"
            }
            return sizeStr
        case .link:
            if let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines),
               let url = URL(string: raw),
               let host = url.host {
                return host
            }
            return nil
        default:
            return nil
        }
    }
}

public enum CategoryFilter: Equatable, Hashable, Sendable {
    case all
    case favorites
    case category(UUID)
}

public enum AppLanguageMode: String, Codable, CaseIterable, Sendable {
    case auto
    case zhHans
    case en
}

public enum PanelPositionMode: String, Codable, CaseIterable, Sendable {
    case center
    case nearCursor
    case menuBar
}

public enum SyncScope: String, Codable, CaseIterable, Sendable {
    case all
    case curatedOnly
}

public enum ClickToPasteMode: String, Codable, CaseIterable, Sendable {
    case doubleClick
    case singleClick
}

public struct HotkeyConfig: Codable, Equatable, Hashable, Sendable {
    // Carbon modifier flags
    public static let cmdFlag: UInt32 = 0x0100
    public static let shiftFlag: UInt32 = 0x0200
    public static let optionFlag: UInt32 = 0x0800
    public static let controlFlag: UInt32 = 0x1000

    /// Default: ⌃C (Control + C)
    public static let `default` = HotkeyConfig(keyCode: 8, modifiers: controlFlag)
    /// Default Paste Queue Hotkey: ⌥⌘V (Option + Command + V)
    public static let defaultQueuePaste = HotkeyConfig(keyCode: 9, modifiers: cmdFlag | optionFlag)

    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var isFunctionKey: Bool {
        Self.functionKeyLabels[keyCode] != nil
    }

    public var isValid: Bool {
        // Reject Escape (53), bare typing keys without modifiers, and dangerous system shortcuts
        if keyCode == 53 { return false }
        let hasModifier = (modifiers & (Self.cmdFlag | Self.optionFlag | Self.controlFlag)) != 0
        if !hasModifier && !isFunctionKey { return false }

        // Block ⌘Q (12), ⌘W (13), ⌘Tab (48), ⌘C (8), ⌘V (9 without shift/option/ctrl), ⌘X (7)
        let isPureCmd = modifiers == Self.cmdFlag
        if isPureCmd && [7, 8, 9, 12, 13, 48].contains(keyCode) {
            return false
        }
        return true
    }

    public var displayString: String {
        var parts = ""
        if (modifiers & Self.controlFlag) != 0 { parts += "⌃" }
        if (modifiers & Self.optionFlag) != 0 { parts += "⌥" }
        if (modifiers & Self.shiftFlag) != 0 { parts += "⇧" }
        if (modifiers & Self.cmdFlag) != 0 { parts += "⌘" }
        parts += Self.keyLabel(for: keyCode)
        return parts
    }

    public static func keyLabel(for keyCode: UInt32) -> String {
        if let f = functionKeyLabels[keyCode] { return f }
        return standardKeyLabels[keyCode] ?? "Key\(keyCode)"
    }

    private static let functionKeyLabels: [UInt32: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18",
        80: "F19", 90: "F20"
    ]

    private static let standardKeyLabels: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/",
        45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`", 51: "⌫",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]
}

public struct ClipSettings: Codable, Equatable, Sendable {
    public static let defaultIgnoredBundleIDs: [String] = [
        "com.apple.keychainaccess",
        "com.apple.Passwords",
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "org.keepassxc.keepassxc",
        "com.lastpass.LastPass"
    ]

    public var hotkey: HotkeyConfig
    public var queuePasteHotkey: HotkeyConfig
    public var panelPosition: PanelPositionMode
    public var clickToPasteMode: ClickToPasteMode
    public var autoPasteEnabled: Bool
    public var pastePlainTextByDefault: Bool
    public var historyLimit: Int
    /// Maximum uncurated storage quota in bytes (0 = unlimited). Favorites & categorized items are always exempt.
    public var maxStorageBytes: Int64
    /// Auto-expire uncurated items older than N days (0 = never). Favorites & categorized items are always exempt.
    public var autoExpireDays: Int
    /// Maximum local single-image capture size in bytes (default 50 MB).
    public var maxCaptureImageBytes: Int
    public var ignoreConcealedContent: Bool
    public var ignoredBundleIDs: [String]
    public var iCloudSyncEnabled: Bool
    public var syncScope: SyncScope
    /// Maximum synced image/blob size in bytes (0 = unlimited, default 25 MB).
    public var maxSyncBlobBytes: Int
    public var customSyncFolderPath: String?
    public var enableImageOCR: Bool
    public var expandSnippetTemplates: Bool
    public var languageMode: AppLanguageMode
    public var showPreviewPane: Bool
    public var showMenuBarIcon: Bool
    public var launchAtLogin: Bool

    public init(
        hotkey: HotkeyConfig = .default,
        queuePasteHotkey: HotkeyConfig = .defaultQueuePaste,
        panelPosition: PanelPositionMode = .center,
        clickToPasteMode: ClickToPasteMode = .doubleClick,
        autoPasteEnabled: Bool = true,
        pastePlainTextByDefault: Bool = false,
        historyLimit: Int = 500,
        maxStorageBytes: Int64 = 500 * 1024 * 1024,
        autoExpireDays: Int = 0,
        maxCaptureImageBytes: Int = 50 * 1024 * 1024,
        ignoreConcealedContent: Bool = true,
        ignoredBundleIDs: [String] = ClipSettings.defaultIgnoredBundleIDs,
        iCloudSyncEnabled: Bool = true,
        syncScope: SyncScope = .all,
        maxSyncBlobBytes: Int = 25 * 1024 * 1024,
        customSyncFolderPath: String? = nil,
        enableImageOCR: Bool = true,
        expandSnippetTemplates: Bool = true,
        languageMode: AppLanguageMode = .auto,
        showPreviewPane: Bool = true,
        showMenuBarIcon: Bool = true,
        launchAtLogin: Bool = false
    ) {
        self.hotkey = hotkey
        self.queuePasteHotkey = queuePasteHotkey
        self.panelPosition = panelPosition
        self.clickToPasteMode = clickToPasteMode
        self.autoPasteEnabled = autoPasteEnabled
        self.pastePlainTextByDefault = pastePlainTextByDefault
        self.historyLimit = historyLimit
        self.maxStorageBytes = maxStorageBytes
        self.autoExpireDays = autoExpireDays
        self.maxCaptureImageBytes = maxCaptureImageBytes
        self.ignoreConcealedContent = ignoreConcealedContent
        self.ignoredBundleIDs = ignoredBundleIDs
        self.iCloudSyncEnabled = iCloudSyncEnabled
        self.syncScope = syncScope
        self.maxSyncBlobBytes = maxSyncBlobBytes
        self.customSyncFolderPath = customSyncFolderPath
        self.enableImageOCR = enableImageOCR
        self.expandSnippetTemplates = expandSnippetTemplates
        self.languageMode = languageMode
        self.showPreviewPane = showPreviewPane
        self.showMenuBarIcon = showMenuBarIcon
        self.launchAtLogin = launchAtLogin
    }

    // Backwards-compatible decoding so v1.0.0 settings.json upgrades seamlessly
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ClipSettings()
        self.hotkey = try c.decodeIfPresent(HotkeyConfig.self, forKey: .hotkey) ?? d.hotkey
        self.queuePasteHotkey = try c.decodeIfPresent(HotkeyConfig.self, forKey: .queuePasteHotkey) ?? d.queuePasteHotkey
        self.panelPosition = try c.decodeIfPresent(PanelPositionMode.self, forKey: .panelPosition) ?? d.panelPosition
        self.clickToPasteMode = try c.decodeIfPresent(ClickToPasteMode.self, forKey: .clickToPasteMode) ?? d.clickToPasteMode
        self.autoPasteEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoPasteEnabled) ?? d.autoPasteEnabled
        self.pastePlainTextByDefault = try c.decodeIfPresent(Bool.self, forKey: .pastePlainTextByDefault) ?? d.pastePlainTextByDefault
        self.historyLimit = try c.decodeIfPresent(Int.self, forKey: .historyLimit) ?? d.historyLimit
        self.maxStorageBytes = try c.decodeIfPresent(Int64.self, forKey: .maxStorageBytes) ?? d.maxStorageBytes
        self.autoExpireDays = try c.decodeIfPresent(Int.self, forKey: .autoExpireDays) ?? d.autoExpireDays
        self.maxCaptureImageBytes = try c.decodeIfPresent(Int.self, forKey: .maxCaptureImageBytes) ?? d.maxCaptureImageBytes
        self.ignoreConcealedContent = try c.decodeIfPresent(Bool.self, forKey: .ignoreConcealedContent) ?? d.ignoreConcealedContent
        self.ignoredBundleIDs = try c.decodeIfPresent([String].self, forKey: .ignoredBundleIDs) ?? d.ignoredBundleIDs
        self.iCloudSyncEnabled = try c.decodeIfPresent(Bool.self, forKey: .iCloudSyncEnabled) ?? d.iCloudSyncEnabled
        self.syncScope = try c.decodeIfPresent(SyncScope.self, forKey: .syncScope) ?? d.syncScope
        self.maxSyncBlobBytes = try c.decodeIfPresent(Int.self, forKey: .maxSyncBlobBytes) ?? d.maxSyncBlobBytes
        self.customSyncFolderPath = try c.decodeIfPresent(String.self, forKey: .customSyncFolderPath)
        self.enableImageOCR = try c.decodeIfPresent(Bool.self, forKey: .enableImageOCR) ?? d.enableImageOCR
        self.expandSnippetTemplates = try c.decodeIfPresent(Bool.self, forKey: .expandSnippetTemplates) ?? d.expandSnippetTemplates
        self.languageMode = try c.decodeIfPresent(AppLanguageMode.self, forKey: .languageMode) ?? d.languageMode
        self.showPreviewPane = try c.decodeIfPresent(Bool.self, forKey: .showPreviewPane) ?? d.showPreviewPane
        self.showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? d.showMenuBarIcon
        self.launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin
    }
}

public struct ClipStoreSnapshot: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var items: [ClipItem]
    public var categories: [ClipCategory]
    public var deletedItemIDs: [UUID: Date]
    public var deletedCategoryIDs: [UUID: Date]

    public init(
        schemaVersion: Int = 1,
        items: [ClipItem] = [],
        categories: [ClipCategory] = ClipCategory.defaults(),
        deletedItemIDs: [UUID: Date] = [:],
        deletedCategoryIDs: [UUID: Date] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.items = items
        self.categories = categories
        self.deletedItemIDs = deletedItemIDs
        self.deletedCategoryIDs = deletedCategoryIDs
    }
}
