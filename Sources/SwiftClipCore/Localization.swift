import Foundation

public struct L10n: Equatable, Sendable {
    public let isChinese: Bool
    public let isMacOS27OrLater: Bool

    public init(
        languageMode: AppLanguageMode,
        preferredLanguages: [String] = Locale.preferredLanguages,
        isMacOS27OrLater: Bool = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    ) {
        self.isMacOS27OrLater = isMacOS27OrLater
        switch languageMode {
        case .zhHans:
            self.isChinese = true
        case .en:
            self.isChinese = false
        case .auto:
            let primary = preferredLanguages.first?.lowercased() ?? "en"
            self.isChinese = primary.hasPrefix("zh")
        }
    }

    public func t(_ en: String, _ zh: String) -> String {
        isChinese ? zh : en
    }

    // MARK: - App & General
    public var appName: String { "SwiftClip" }
    public var searchPlaceholder: String { t("Search clipboard…", "搜索剪贴板…") }
    public var emptyHistoryTitle: String { t("Clipboard is Ready", "剪贴板已就绪") }
    public var emptyHistorySubtitle: String { t("Copy text, links, colors, images, or files anywhere with ⌘C.", "在任意应用中按下 ⌘C 复制文本、链接、颜色、图片或文件。") }
    public var emptySearchTitle: String { t("No Matches", "未找到匹配内容") }
    public var emptySearchSubtitle: String { t("Try another keyword or press Tab to switch categories.", "换个关键词试试，或按 Tab 切换分类。") }
    public var emptyFavoritesTitle: String { t("No Favorites Yet", "还没有收藏内容") }
    public var emptyFavoritesSubtitle: String { t("Press ⌘F on any clip to keep it permanently synced and protected.", "选中任意剪贴板记录按 ⌘F 收藏，永久保留不自动清理。") }
    public var emptyCategoryTitle: String { t("Category is Empty", "该分类暂无内容") }
    public var emptyCategorySubtitle: String { t("Tag any clip into this category or click + to add a reusable snippet.", "在预览栏一键为内容打上此分类标签，或点击 + 新建常用片段。") }

    // MARK: - Built-in Categories
    public var filterAll: String { t("All", "全部") }
    public var filterFavorites: String { t("Favorites", "收藏") }
    public var categoryWork: String { t("Work", "工作") }
    public var categoryLife: String { t("Life", "生活") }
    public var categoryPersonal: String { t("Personal", "个人") }

    // MARK: - Kind Labels
    public func kindLabel(_ kind: ClipKind) -> String {
        switch kind {
        case .text: return t("Text", "文本")
        case .richText: return t("Rich Text", "富文本")
        case .link: return t("Link", "链接")
        case .color: return t("Color", "颜色")
        case .image: return t("Image", "图片")
        case .file: return t("Files", "文件")
        }
    }

    // MARK: - Actions
    public var paste: String { t("Paste", "粘贴") }
    public var pastePlainText: String { t("Paste Plain Text", "纯文本粘贴") }
    public var copyOnly: String { t("Copy Only", "仅复制") }
    public var favorite: String { t("Favorite", "收藏") }
    public var unfavorite: String { t("Unfavorite", "取消收藏") }
    public var categories: String { t("Categories", "分类") }
    public var addCategory: String { t("New Category", "新建分类") }
    public var editCategory: String { t("Edit Category", "编辑分类") }
    public var deleteCategory: String { t("Delete Category", "删除分类") }
    public var newSnippet: String { t("New Snippet", "新建常用片段") }
    public var editItem: String { t("Edit", "编辑") }
    public var delete: String { t("Delete", "删除") }
    public var openURL: String { t("Open Link", "打开链接") }
    public var revealInFinder: String { t("Reveal in Finder", "在访达中显示") }
    public var save: String { t("Save", "保存") }
    public var cancel: String { t("Cancel", "取消") }
    public var close: String { t("Close", "关闭") }
    public var done: String { t("Done", "完成") }
    public var clearHistory: String { t("Clear Unfavorited History", "清空未收藏历史") }
    public var settings: String { t("Settings", "设置") }
    public var quit: String { t("Quit SwiftClip", "退出 SwiftClip") }
    public var showClipboard: String { t("Open Clipboard", "呼出剪贴板") }
    public var pauseMonitoring: String { t("Pause Monitoring", "暂停监听") }
    public var resumeMonitoring: String { t("Resume Monitoring", "恢复监听") }

    // MARK: - Shortcut Bar
    public var hintPaste: String { t("Paste", "粘贴") }
    public var hintPlainText: String { t("Plain", "纯文本") }
    public var hintFavorite: String { t("Favorite", "收藏") }
    public var hintCategory: String { t("Category", "切分类") }
    public var hintQuickPaste: String { t("Quick", "快贴") }
    public var hintClose: String { t("Close", "关闭") }
    public var enableAutoPastePill: String { t("Enable Auto-Paste", "开启自动粘贴") }

    // MARK: - Preview & Metadata
    public var previewTitle: String { t("Preview", "预览") }
    public var sourceLabel: String { t("Source", "来源") }
    public var unknownSource: String { t("Snippet", "手动片段") }
    public var charactersUnit: String { t("chars", "字符") }
    public var wordsUnit: String { t("words", "词") }
    public var linesUnit: String { t("lines", "行") }
    public var copiedToast: String { t("Copied · Press ⌘V to paste", "已复制 · 按 ⌘V 粘贴") }
    public var plainCopiedToast: String { t("Copied as plain text", "已复制纯文本") }
    public var snippetTitlePlaceholder: String { t("Title (optional, e.g. Work Email)", "标题（可选，例如：常用邮箱 / 地址）") }
    public var snippetContentPlaceholder: String { t("Content to save for instant reuse…", "输入需要随时一键调用的内容…") }
    public var categoryNamePlaceholder: String { t("Category name (e.g. Prompts, Code)", "分类名称（如：工作、生活、个人、提示词）") }
    public var iconLabel: String { t("Icon", "图标") }
    public var colorLabel: String { t("Color", "颜色") }
    public var addToFavorites: String { t("Add to Favorites", "同时加入收藏") }

    // MARK: - iCloud Sync
    public var iCloudSyncTitle: String { t("iCloud Drive Sync", "iCloud 云盘同步") }
    public var iCloudSyncSubtitle: String { t("Automatically sync favorites, categories, and clipboard items across your Macs via iCloud Drive.", "通过系统 iCloud 云盘在你的多台 Mac 间自动同步收藏、分类与剪贴板记录。") }
    public var syncStatusIdle: String { t("iCloud Synced", "iCloud 已同步") }
    public var syncStatusSyncing: String { t("Syncing…", "正在同步…") }
    public var syncStatusDisabled: String { t("Sync Off", "同步已关闭") }
    public var syncStatusUnavailable: String { t("iCloud Drive Unavailable", "未检测到 iCloud 云盘") }
    public var syncNow: String { t("Sync Now", "立即同步") }
    public var revealSyncFolder: String { t("Open Sync Folder", "在访达中打开同步目录") }
    public var syncScopeLabel: String { t("Sync Scope", "同步范围") }
    public var syncScopeAll: String { t("All History & Favorites", "全部历史与收藏") }
    public var syncScopeCurated: String { t("Favorites & Categorized Only", "仅同步收藏与已分类内容") }
    public var maxSyncImageSize: String { t("Max Synced Image Size", "单张同步图片上限") }
    public var maxCaptureImageSize: String { t("Max Local Image Capture Size", "本地单张图片捕获上限") }
    public var unlimitedLabel: String { t("Unlimited", "不限") }
    public var neverLabel: String { t("Never", "永不过期") }

    // MARK: - Smart Cleanup & Quota
    public var storageQuotaLabel: String { t("Auto-Cleanup Storage Quota", "缓存容量自动清理上限") }
    public var autoExpireLabel: String { t("Auto-Expire Uncurated History", "未收藏历史按时间自动过期") }
    public var daysUnit: String { t("days", "天") }
    public var uncuratedCacheLabel: String { t("Uncurated Cache", "未收藏缓存") }
    public var protectedCuratedLabel: String { t("Protected Favorites & Categories", "受保护收藏与分类") }
    public var runCleanupNow: String { t("Clean Up Now", "立即按规则清理") }

    // MARK: - Apple Silicon OCR
    public var ocrSectionLabel: String { t("On-Device Image OCR (Neural Engine)", "本机截图文字识别 (OCR)") }
    public var ocrSectionDesc: String { t("Automatically indexes Chinese & English text inside copied screenshots for instant search & extraction.", "通过苹果芯片神经网络引擎自动识别截图中的中英文文字，支持直接搜索截图并一键提取文字。") }
    public var copyOCRText: String { t("Copy OCR Text", "提取图中文字") }
    public var ocrCopiedToast: String { t("Copied recognized text from image", "已提取并复制图片文字") }
    public var ocrRecognizing: String { t("Recognizing text…", "正在识别文字…") }
    public var ocrTextHeader: String { t("Recognized Text (OCR)", "识别到的文字 (OCR)") }

    // MARK: - Smart Text Transforms
    public var transformMenuTitle: String { t("Transform & Paste", "智能转换并粘贴") }
    public func transformLabel(_ action: TextTransformAction) -> String {
        switch action {
        case .singleLine: return t("Join to Single Line", "合并为单行（去换行）")
        case .trimWhitespace: return t("Trim Whitespace", "去除多余空格")
        case .uppercase: return t("UPPERCASE", "全部大写 (UPPERCASE)")
        case .lowercase: return t("lowercase", "全部小写 (lowercase)")
        case .titleCase: return t("Title Case", "首字母大写 (Title Case)")
        case .prettyJSON: return t("Format Pretty JSON", "格式化 JSON")
        case .minifyJSON: return t("Minify JSON", "压缩单行 JSON")
        case .deduplicateLines: return t("Remove Duplicate Lines", "按行去重")
        case .urlDecode: return t("URL Decode", "URL 解码")
        case .urlEncode: return t("URL Encode", "URL 编码")
        }
    }

    // MARK: - Paste Queue (Sequential Stack)
    public var queueTitle: String { t("Paste Queue", "连续粘贴队列") }
    public var addToQueue: String { t("Add to Paste Queue", "加入顺序粘贴队列") }
    public var removeFromQueue: String { t("Remove from Queue", "移出粘贴队列") }
    public var clearQueue: String { t("Clear Queue", "清空队列") }
    public var pasteNextInQueue: String { t("Paste Next in Queue", "粘贴队列下一项") }
    public var queueHotkeyLabel: String { t("Paste Queue Shortcut", "顺序粘贴队列快捷键") }
    public var autoQueueMode: String { t("Auto-Queue Copies", "自动连续入队模式") }
    public var queueEmptyToast: String { t("Paste queue is empty", "粘贴队列已为空") }
    public func queueCountPill(_ count: Int) -> String {
        isChinese ? "队列 \(count) 项" : "Queue: \(count)"
    }
    public func queueEnqueuedToast(_ count: Int) -> String {
        isChinese ? "已加入粘贴队列（共 \(count) 项）" : "Added to Paste Queue (\(count) queued)"
    }
    public func queuePastedRemainingToast(_ remaining: Int) -> String {
        if remaining == 0 {
            return t("Paste Queue complete", "队列全部粘贴完成")
        }
        return isChinese ? "队列剩余 \(remaining) 项" : "\(remaining) left in Paste Queue"
    }

    // MARK: - Dynamic Snippet Templates
    public var templateToggleLabel: String { t("Expand Dynamic Snippet Variables", "启用动态模板变量展开") }
    public var templateToggleDesc: String { t("Auto-replaces {{date}}, {{time}}, {{datetime}}, {{weekday}}, {{uuid}} when pasting snippets.", "粘贴常用片段时自动替换为实时日期与时间：{{date}}、{{time}}、{{datetime}}、{{weekday}}、{{uuid}}。") }
    public var templateBadge: String { t("Template", "动态模板") }
    public var templateHint: String { t("Supports {{date}} {{time}} {{datetime}} {{weekday}} {{uuid}}", "支持变量：{{date}} {{time}} {{datetime}} {{weekday}} {{uuid}}") }

    // MARK: - Type Filter
    public var typeFilterAll: String { t("All Types", "全部类型") }
    public var hintQueue: String { t("Queue", "入队") }
    public var hintTransform: String { t("Transform", "转换") }
    public var quickTagLabel: String { t("Move to Category", "移动到分类") }
    public var uncategorizedLabel: String { t("Uncategorized (All)", "不分类（仅全部）") }
    public var removeFromCategoryLabel: String { t("Remove from Category", "移出当前分类") }
    public func categorizedToast(_ categoryName: String) -> String {
        isChinese ? "已移至「\(categoryName)」" : "Moved to \"\(categoryName)\""
    }
    public func favoritedToast() -> String {
        t("Moved to Favorites", "已移至「收藏」")
    }

    // MARK: - Click Mode, Direct Type & Bulk Delete
    public var clickBehaviorLabel: String { t("Mouse Click Action", "鼠标点击自动输入") }
    public var clickDoubleLabel: String { t("Double-Click to Input", "双击自动输入到输入框") }
    public var clickSingleLabel: String { t("Single-Click to Input", "单击直接输入到输入框") }
    public var typeDirectly: String { t("Type Directly (Bypass Paste Block)", "直接模拟键入（突破禁止粘贴）") }
    public var deleteAllKeepFavorites: String { t("Delete All (Keep Favorites)", "删除全部（保留收藏）") }
    public var deleteCategoryKeepFavorites: String { t("Clear Category (Keep Favorites)", "清空本分类（保留收藏）") }
    public var undoDeleteLabel: String { t("Undo Delete", "撤销删除") }
    public var accessibilityHintToast: String {
        if isMacOS27OrLater {
            return t("Copied · Grant System & App Protection Override for auto-input", "已复制 · 在「系统与App保护覆盖」授权后即可自动输入")
        }
        return t("Copied · Grant Accessibility for instant auto-input", "已复制 · 开启辅助功能后即可双击自动输入")
    }
    public func clearedHistoryToast(removed: Int, protected: Int) -> String {
        if removed == 0 {
            return isChinese
                ? "暂无可清理项（已保护 \(protected) 条收藏/分类）"
                : "Nothing to clear (\(protected) favorites/categories protected)"
        }
        return isChinese
            ? "已删除 \(removed) 条（已保留 \(protected) 条收藏/分类 · ⌘Z 可撤销）"
            : "Deleted \(removed) items (\(protected) protected · ⌘Z to undo)"
    }
    public func restoredHistoryToast(_ count: Int) -> String {
        isChinese ? "已撤销并恢复 \(count) 条记录" : "Restored \(count) deleted items"
    }

    // MARK: - Settings Tabs & Options
    public var tabGeneral: String { t("General", "通用") }
    public var tabCategories: String { t("Categories", "分类") }
    public var tabSync: String { t("iCloud Sync", "iCloud 同步") }
    public var tabPrivacy: String { t("Privacy", "隐私与存储") }

    public var globalHotkeyLabel: String { t("Global Shortcut", "全局呼出快捷键") }
    public var hotkeyRecordHint: String { t("Press shortcut… (Esc to cancel)", "请按下快捷键…（Esc 取消）") }
    public var hotkeyReset: String { t("Reset", "恢复默认") }
    public var panelPositionLabel: String { t("Panel Position", "面板呼出位置") }
    public var positionCenter: String { t("Active Screen Center", "当前屏幕居中") }
    public var positionNearCursor: String { t("Near Mouse Cursor", "跟随鼠标光标") }
    public var positionMenuBar: String { t("Below Menu Bar", "菜单栏下方") }
    public var pasteBehaviorLabel: String { t("Instant Auto-Paste", "选中后自动粘贴") }
    public var pasteBehaviorDesc: String {
        if isMacOS27OrLater {
            return t("Automatically pastes into the active app via macOS System & App Protection Override.", "已获得「系统与App保护覆盖」权限，选中后直接粘贴到当前光标处。")
        }
        return t("Automatically pastes into the active app using macOS Accessibility.", "通过 macOS 辅助功能权限直接粘贴到当前光标处。")
    }
    public var plainTextDefaultLabel: String { t("Always Paste as Plain Text", "默认纯文本粘贴") }
    public var showPreviewLabel: String { t("Show Preview Inspector", "显示右侧预览栏") }
    public var launchAtLoginLabel: String { t("Launch at Login", "开机自动启动") }
    public var languageLabel: String { t("Language", "界面语言") }
    public var languageAuto: String { t("Follow System", "跟随系统") }
    public var languageChinese: String { "简体中文" }
    public var languageEnglish: String { "English" }

    public var accessibilityGranted: String {
        if isMacOS27OrLater {
            return t("System & App Protection Override Granted", "系统与App保护覆盖权限已开启")
        }
        return t("Accessibility Granted", "辅助功能权限已开启")
    }
    public var accessibilityMissing: String {
        if isMacOS27OrLater {
            return t("Enable “System & App Protection Override” for Auto-Paste", "自动粘贴需要开启「系统与App保护覆盖」权限")
        }
        return t("Accessibility Needed for Auto-Paste", "自动粘贴需要开启辅助功能权限")
    }
    public var accessibilityReauthHint: String {
        if isMacOS27OrLater {
            return t(
                "macOS 27 moved this from Accessibility to Privacy & Security → System & App Protection Override (not “Accessibility”). Click “+” to add SwiftClip and enable “Control Your Entire Mac and All Apps”. If updating from an older build, remove the old entry first, then re-add.",
                "macOS 27 已将原「辅助功能」更名并移至「隐私与安全 → 系统与App保护覆盖」（注意不是「无障碍」）。若列表未显示 SwiftClip，请点「+ → 选取App…」添加并开启「控制整台Mac和所有App」；从旧版升级失效时请先点「移除访问权限」再重新添加。"
            )
        }
        return t(
            "After updating from an older build, remove the old SwiftClip entry with \"-\" in Accessibility, then re-add /Applications/SwiftClip.app.",
            "从旧版升级后若列表里已有旧 SwiftClip，请先选中点「-」移除，再点「+」重新勾选 /Applications/SwiftClip.app。"
        )
    }
    public var grantAccessButton: String { t("Grant Access", "前往开启") }
    public var revealAppButton: String { t("Reveal App", "定位应用") }
    public var openSettingsButton: String { t("Open Settings", "打开设置") }
    public var pasteboardAccessLabel: String { t("“Paste from Other Apps” Access", "「从其他App粘贴」权限") }
    public var pasteboardAccessDeniedTitle: String { t("Clipboard Capture Blocked by macOS", "剪贴板读取已被系统拦截") }
    public var pasteboardAccessHint: String {
        t(
            "In System Settings → Privacy & Security → Paste from Other Apps, set SwiftClip to “Always Allow” so background capture works silently.",
            "在系统设置「隐私与安全 → 从其他App粘贴」中将 SwiftClip 设为「始终允许」，可避免后台监听剪贴板时反复弹窗或被拦截。"
        )
    }

    public var historyLimitLabel: String { t("History Retention Limit", "历史记录保留上限") }
    public var historyProtectedNote: String { t("Favorited and categorized items are never automatically pruned.", "已收藏和已分类的记录永远不会被自动清理。") }
    public var ignorePasswordsLabel: String { t("Auto-Ignore Password Managers", "自动跳过密码管理器") }
    public var ignorePasswordsDesc: String { t("Skips concealed/transient clipboard data from 1Password, Apple Passwords, Bitwarden, etc.", "自动忽略 1Password、系统密码、Bitwarden 等受保护的隐私剪贴板数据。") }
    public var ignoredAppsLabel: String { t("Ignored Apps", "忽略的应用列表") }
    public var addIgnoredAppPlaceholder: String { t("Bundle ID (e.g. com.apple.Passwords)", "输入 Bundle ID（例如 com.apple.Passwords）") }
    public var addButton: String { t("Add", "添加") }
    public var storageUsageLabel: String { t("Local Storage", "本地存储占用") }
    public var clearHistoryConfirm: String { t("Clear all unfavorited and uncategorized items?", "确定清空所有未收藏且未分类的历史记录吗？") }

    // MARK: - Relative Time
    public func relativeTime(from date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 10 {
            return t("Just now", "刚刚")
        } else if seconds < 60 {
            return isChinese ? "\(seconds) 秒前" : "\(seconds)s ago"
        } else if seconds < 3600 {
            let mins = seconds / 60
            return isChinese ? "\(mins) 分钟前" : "\(mins)m ago"
        } else if seconds < 86400 {
            let hours = seconds / 3600
            return isChinese ? "\(hours) 小时前" : "\(hours)h ago"
        } else {
            let days = seconds / 86400
            return isChinese ? "\(days) 天前" : "\(days)d ago"
        }
    }

    public func itemCountLabel(_ count: Int) -> String {
        isChinese ? "\(count) 项" : "\(count) items"
    }

    // MARK: - Software Updates
    public var updatesTitle: String { t("Software Update", "软件更新") }
    public var checkForUpdates: String { t("Check for Updates", "检查更新") }
    public var checkForUpdatesMenu: String { t("Check for Updates…", "检查更新…") }
    public var checkingUpdates: String { t("Checking…", "正在检查…") }
    public var updateUpToDate: String { t("Up to date", "已是最新") }
    public var updateCheckFailed: String { t("Unable to reach GitHub", "暂时无法连接 GitHub") }
    public var openReleasesPage: String { t("GitHub Releases", "GitHub 发布页") }
    public var updateNote: String { t("Checks GitHub Releases only when you click. Download the latest DMG and drag to Applications to update.", "仅在你主动点击时检查 GitHub 发布页；发现新版后下载 DMG 拖入应用程序覆盖即可。") }
    public func updateAvailableBadge(_ version: String) -> String {
        isChinese ? "新版 v\(version)" : "New v\(version)"
    }
    public func downloadUpdateLabel(_ version: String) -> String {
        isChinese ? "下载新版 v\(version)…" : "Download v\(version)…"
    }
    public func updateUpToDateToast(_ version: String) -> String {
        isChinese ? "SwiftClip 已是最新版（v\(version)）" : "SwiftClip is up to date (v\(version))"
    }
    public func updateAvailableToast(_ version: String) -> String {
        isChinese ? "发现 SwiftClip 新版 v\(version)" : "SwiftClip v\(version) is available"
    }
    public func updateAlertTitle(_ version: String) -> String {
        isChinese ? "发现 SwiftClip 新版 v\(version)" : "SwiftClip v\(version) is Available"
    }
    public func updateAlertMessage(current: String?, latest: String) -> String {
        let cur = current.map { "v\($0)" } ?? t("dev", "开发版")
        return isChinese
            ? "当前版本为 \(cur)，GitHub 最新版本为 v\(latest)。\n\n点击「下载新版」前往 GitHub Releases 获取 DMG 并覆盖至应用程序即可保留全部历史记录与分类。"
            : "Current version: \(cur). Latest release on GitHub: v\(latest).\n\nClick Download to open GitHub Releases and drag the new app into Applications — your history and categories are preserved."
    }
    public var updateLaterButton: String { t("Later", "稍后") }
}
