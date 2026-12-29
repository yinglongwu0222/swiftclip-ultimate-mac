import AppKit
import SwiftClipCore
import SwiftUI

public struct SettingsView: View {
    @ObservedObject public var store: AppStore

    @State private var selectedTab: SettingsTab = .general
    @State private var newIgnoredBundleID: String = ""
    @State private var editingCategoryID: UUID?
    @State private var newCatName: String = ""
    @State private var newCatSymbol: String = "tag.fill"
    @State private var newCatColor: ClipCategoryColor = .blue
    @State private var showClearConfirm: Bool = false

    private enum SettingsTab: String, CaseIterable, Identifiable {
        case general, categories, sync, privacy
        var id: String { rawValue }
    }

    public var body: some View {
        let l10n = store.l10n
        VStack(spacing: 0) {
            // Segmented macOS Toolbar Tabs
            HStack(spacing: 6) {
                tabButton(.general, title: l10n.tabGeneral, icon: "gearshape.fill")
                tabButton(.categories, title: l10n.tabCategories, icon: "tag.fill")
                tabButton(.sync, title: l10n.tabSync, icon: "icloud.fill")
                tabButton(.privacy, title: l10n.tabPrivacy, icon: "lock.shield.fill")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            ScrollView {
                Group {
                    switch selectedTab {
                    case .general: generalTab(l10n: l10n)
                    case .categories: categoriesTab(l10n: l10n)
                    case .sync: syncTab(l10n: l10n)
                    case .privacy: privacyTab(l10n: l10n)
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 530, height: 520)
        .onChange(of: store.focusGeneralTabToken) { _, _ in
            selectedTab = .general
        }
        .alert(l10n.clearHistory, isPresented: $showClearConfirm) {
            Button(l10n.cancel, role: .cancel) {}
            Button(l10n.delete, role: .destructive) {
                store.clearUnfavoritedHistory()
            }
        } message: {
            Text(l10n.clearHistoryConfirm)
        }
    }

    private func tabButton(_ tab: SettingsTab, title: String, icon: String) -> some View {
        let active = selectedTab == tab
        return Button {
            selectedTab = tab
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                Text(title)
                    .font(.system(size: 12, weight: active ? .semibold : .medium))
            }
            .foregroundStyle(active ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? Color.accentColor : Color.primary.opacity(0.055))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - General Tab

    @ViewBuilder
    private func generalTab(l10n: L10n) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Accessibility / System & App Protection Override Status Banner
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: store.hasAccessibilityPermission ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(store.hasAccessibilityPermission ? Color(nsColor: .systemGreen) : Color(nsColor: .systemOrange))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.hasAccessibilityPermission ? l10n.accessibilityGranted : l10n.accessibilityMissing)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(store.hasAccessibilityPermission ? l10n.pasteBehaviorDesc : l10n.accessibilityReauthHint)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 4)
                }

                if !store.hasAccessibilityPermission {
                    HStack(spacing: 8) {
                        Button(l10n.grantAccessButton) {
                            store.requestAccessibilityAccess()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button(l10n.revealAppButton) {
                            store.revealAppInFinder()
                        }
                        .controlSize(.small)
                    }
                    .padding(.leading, 30)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill((store.hasAccessibilityPermission ? Color(nsColor: .systemGreen) : Color(nsColor: .systemOrange)).opacity(0.1))
            )

            if store.pasteboardAccessState == .denied {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "doc.on.clipboard.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Color(nsColor: .systemOrange))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.pasteboardAccessDeniedTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(l10n.pasteboardAccessHint)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button(l10n.openSettingsButton) {
                        store.openPasteboardSettings()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .systemOrange).opacity(0.1))
                )
            }

            settingsCard {
                HStack {
                    Text(l10n.globalHotkeyLabel)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    HotkeyRecorderControl(
                        config: Binding(
                            get: { store.settings.hotkey },
                            set: { newConfig in store.updateSettings { $0.hotkey = newConfig } }
                        ),
                        l10n: l10n,
                        onBeginRecording: {
                            store.hotkeyManager.unregister(slot: .togglePanel)
                        },
                        onEndRecording: {
                            _ = store.registerConfiguredHotkey()
                        }
                    )
                    Button(l10n.hotkeyReset) {
                        store.updateSettings { $0.hotkey = .default }
                    }
                    .controlSize(.small)
                }

                Divider()

                HStack {
                    Text(l10n.queueHotkeyLabel)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    HotkeyRecorderControl(
                        config: Binding(
                            get: { store.settings.queuePasteHotkey },
                            set: { newConfig in store.updateSettings { $0.queuePasteHotkey = newConfig } }
                        ),
                        l10n: l10n,
                        onBeginRecording: {
                            store.hotkeyManager.unregister(slot: .pasteNextQueue)
                        },
                        onEndRecording: {
                            _ = store.registerConfiguredHotkey()
                        }
                    )
                    Button(l10n.hotkeyReset) {
                        store.updateSettings { $0.queuePasteHotkey = .defaultQueuePaste }
                    }
                    .controlSize(.small)
                }

                Divider()

                HStack {
                    Text(l10n.panelPositionLabel)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.panelPosition },
                        set: { val in store.updateSettings { $0.panelPosition = val } }
                    )) {
                        Text(l10n.positionCenter).tag(PanelPositionMode.center)
                        Text(l10n.positionNearCursor).tag(PanelPositionMode.nearCursor)
                        Text(l10n.positionMenuBar).tag(PanelPositionMode.menuBar)
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }

                Divider()

                HStack {
                    Text(l10n.clickBehaviorLabel)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.clickToPasteMode },
                        set: { val in store.updateSettings { $0.clickToPasteMode = val } }
                    )) {
                        Text(l10n.clickDoubleLabel).tag(ClickToPasteMode.doubleClick)
                        Text(l10n.clickSingleLabel).tag(ClickToPasteMode.singleClick)
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }

                Divider()

                HStack {
                    Text(l10n.languageLabel)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.languageMode },
                        set: { val in store.updateSettings { $0.languageMode = val } }
                    )) {
                        Text(l10n.languageAuto).tag(AppLanguageMode.auto)
                        Text(l10n.languageChinese).tag(AppLanguageMode.zhHans)
                        Text(l10n.languageEnglish).tag(AppLanguageMode.en)
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }
            }

            settingsCard {
                Toggle(l10n.pasteBehaviorLabel, isOn: Binding(
                    get: { store.settings.autoPasteEnabled },
                    set: { val in store.updateSettings { $0.autoPasteEnabled = val } }
                ))
                Divider()
                Toggle(l10n.plainTextDefaultLabel, isOn: Binding(
                    get: { store.settings.pastePlainTextByDefault },
                    set: { val in store.updateSettings { $0.pastePlainTextByDefault = val } }
                ))
                Divider()
                Toggle(l10n.showPreviewLabel, isOn: Binding(
                    get: { store.settings.showPreviewPane },
                    set: { val in store.updateSettings { $0.showPreviewPane = val } }
                ))
                Divider()
                Toggle(l10n.launchAtLoginLabel, isOn: Binding(
                    get: { store.settings.launchAtLogin },
                    set: { val in store.updateSettings { $0.launchAtLogin = val } }
                ))
                Divider()
                Toggle(isOn: Binding(
                    get: { store.settings.enableImageOCR },
                    set: { val in store.updateSettings { $0.enableImageOCR = val } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.ocrSectionLabel)
                        Text(l10n.ocrSectionDesc)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                Toggle(isOn: Binding(
                    get: { store.settings.expandSnippetTemplates },
                    set: { val in store.updateSettings { $0.expandSnippetTemplates = val } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.templateToggleLabel)
                        Text(l10n.templateToggleDesc)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.system(size: 12.5))

            // Software Update Card
            settingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(l10n.updatesTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(store.currentAppVersion.map { "v\($0)" } ?? "dev")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        switch store.updateStatus {
                        case .idle:
                            EmptyView()
                        case .checking:
                            Text(l10n.checkingUpdates)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        case .upToDate:
                            Text(l10n.updateUpToDate)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color(nsColor: .systemGreen))
                        case .updateAvailable(let rel):
                            Text(l10n.updateAvailableBadge(rel.version))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        case .failed(let msg):
                            Text(msg)
                                .font(.system(size: 11))
                                .foregroundStyle(Color(nsColor: .systemOrange))
                        }
                    }

                    Text(l10n.updateNote)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        if let rel = store.availableRelease {
                            Button(l10n.downloadUpdateLabel(rel.version)) {
                                store.openReleasesPage()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        Button(store.updateStatus == .checking ? l10n.checkingUpdates : l10n.checkForUpdates) {
                            store.checkForUpdates()
                        }
                        .disabled(store.updateStatus == .checking)
                        .controlSize(.small)

                        Button(l10n.openReleasesPage) {
                            store.openReleasesPage()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    // MARK: - Categories Tab

    @ViewBuilder
    private func categoriesTab(l10n: L10n) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            settingsCard {
                ForEach(Array(store.categories.enumerated()), id: \.element.id) { idx, category in
                    if idx > 0 { Divider() }
                    HStack(spacing: 10) {
                        Image(systemName: category.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 7).fill(category.color.swiftUIColor))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(category.localizedName(using: l10n))
                                .font(.system(size: 13, weight: .medium))
                            Text(l10n.itemCountLabel(store.itemCount(for: category.id)))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            editingCategoryID = category.id
                            newCatName = category.localizedName(using: l10n)
                            newCatSymbol = category.symbolName
                            newCatColor = category.color
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help(l10n.editCategory)

                        Button {
                            store.moveCategory(id: category.id, direction: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .buttonStyle(.borderless)
                        .disabled(idx == 0)

                        Button {
                            store.moveCategory(id: category.id, direction: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .buttonStyle(.borderless)
                        .disabled(idx == store.categories.count - 1)

                        Button(role: .destructive) {
                            if editingCategoryID == category.id {
                                editingCategoryID = nil
                                newCatName = ""
                            }
                            store.deleteCategory(id: category.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color(nsColor: .systemRed))
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            // Quick Add / Edit Category Card
            settingsCard {
                HStack {
                    Text(editingCategoryID == nil ? l10n.addCategory : l10n.editCategory)
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    if editingCategoryID != nil {
                        Button(l10n.cancel) {
                            editingCategoryID = nil
                            newCatName = ""
                            newCatSymbol = "tag.fill"
                            newCatColor = .blue
                        }
                        .controlSize(.small)
                    }
                }

                HStack(spacing: 8) {
                    TextField(l10n.categoryNamePlaceholder, text: $newCatName)
                        .textFieldStyle(.roundedBorder)
                    Button(editingCategoryID == nil ? l10n.addButton : l10n.save) {
                        if let editID = editingCategoryID {
                            store.updateCategory(id: editID, name: newCatName, symbolName: newCatSymbol, color: newCatColor)
                            editingCategoryID = nil
                        } else {
                            store.createCategory(name: newCatName, symbolName: newCatSymbol, color: newCatColor)
                        }
                        newCatName = ""
                        newCatSymbol = "tag.fill"
                        newCatColor = .blue
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newCatName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                HStack(spacing: 7) {
                    ForEach(ClipCategoryColor.allCases, id: \.self) { option in
                        Button {
                            newCatColor = option
                        } label: {
                            Circle()
                                .fill(option.swiftUIColor)
                                .frame(width: 19, height: 19)
                                .overlay(Circle().strokeBorder(Color.white, lineWidth: newCatColor == option ? 2 : 0))
                        }
                        .buttonStyle(.plain)
                    }
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 8), spacing: 5) {
                    ForEach(ClipCategory.curatedSymbols, id: \.self) { sym in
                        Button {
                            newCatSymbol = sym
                        } label: {
                            Image(systemName: sym)
                                .font(.system(size: 12))
                                .foregroundStyle(newCatSymbol == sym ? Color.white : Color.primary)
                                .frame(width: 30, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(newCatSymbol == sym ? newCatColor.swiftUIColor : Color.primary.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - iCloud Sync Tab

    @ViewBuilder
    private func syncTab(l10n: L10n) -> some View {
        let iCloudAvailable = ICloudSyncEngine.isICloudDriveAvailable()
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: iCloudAvailable ? "icloud.fill" : "icloud.slash")
                    .font(.system(size: 22))
                    .foregroundStyle(iCloudAvailable ? Color(nsColor: .systemBlue) : Color.secondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.iCloudSyncTitle)
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(l10n.iCloudSyncSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            settingsCard {
                Toggle(l10n.iCloudSyncTitle, isOn: Binding(
                    get: { store.settings.iCloudSyncEnabled },
                    set: { val in store.updateSettings { $0.iCloudSyncEnabled = val } }
                ))
                .font(.system(size: 12.5, weight: .medium))

                Divider()

                HStack {
                    Text(l10n.syncScopeLabel)
                        .font(.system(size: 12.5))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.syncScope },
                        set: { val in store.updateSettings { $0.syncScope = val } }
                    )) {
                        Text(l10n.syncScopeAll).tag(SyncScope.all)
                        Text(l10n.syncScopeCurated).tag(SyncScope.curatedOnly)
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }

                Divider()

                HStack {
                    Text(l10n.maxSyncImageSize)
                        .font(.system(size: 12.5))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.maxSyncBlobBytes },
                        set: { val in store.updateSettings { $0.maxSyncBlobBytes = val } }
                    )) {
                        Text("5 MB").tag(5 * 1024 * 1024)
                        Text("10 MB").tag(10 * 1024 * 1024)
                        Text("25 MB").tag(25 * 1024 * 1024)
                        Text("50 MB").tag(50 * 1024 * 1024)
                        Text(l10n.unlimitedLabel).tag(0)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                }
            }

            settingsCard {
                HStack {
                    syncStatusSummary(l10n: l10n)
                    Spacer()
                    Button(l10n.syncNow) {
                        store.triggerManualSync()
                    }
                    .disabled(!store.settings.iCloudSyncEnabled)
                    .controlSize(.small)

                    Button(l10n.revealSyncFolder) {
                        store.revealSyncFolderInFinder()
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder
    private func syncStatusSummary(l10n: L10n) -> some View {
        switch store.syncStatus {
        case .synced(let date):
            Label("\(l10n.syncStatusIdle) · \(l10n.relativeTime(from: date))", systemImage: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Color(nsColor: .systemGreen))
        case .syncing:
            Label(l10n.syncStatusSyncing, systemImage: "arrow.triangle.2.circlepath")
                .font(.system(size: 12))
                .foregroundStyle(Color(nsColor: .systemBlue))
        case .disabled:
            Label(l10n.syncStatusDisabled, systemImage: "pause.circle")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        case .unavailable:
            Label(l10n.syncStatusUnavailable, systemImage: "exclamationmark.triangle")
                .font(.system(size: 12))
                .foregroundStyle(Color(nsColor: .systemOrange))
        case .error(let msg):
            Label(msg, systemImage: "xmark.octagon")
                .font(.system(size: 11.5))
                .foregroundStyle(Color(nsColor: .systemRed))
                .lineLimit(1)
        }
    }

    // MARK: - Privacy & Storage Tab

    @ViewBuilder
    private func privacyTab(l10n: L10n) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingsCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.historyLimitLabel)
                            .font(.system(size: 12.5, weight: .medium))
                        Text(l10n.historyProtectedNote)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.historyLimit },
                        set: { val in store.updateSettings { $0.historyLimit = val } }
                    )) {
                        Text("100").tag(100)
                        Text("250").tag(250)
                        Text("500").tag(500)
                        Text("1000").tag(1000)
                        Text("2000").tag(2000)
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }

                Divider()

                HStack {
                    Text(l10n.storageQuotaLabel)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.maxStorageBytes },
                        set: { val in store.updateSettings { $0.maxStorageBytes = val } }
                    )) {
                        Text("100 MB").tag(Int64(100 * 1024 * 1024))
                        Text("250 MB").tag(Int64(250 * 1024 * 1024))
                        Text("500 MB").tag(Int64(500 * 1024 * 1024))
                        Text("1 GB").tag(Int64(1024 * 1024 * 1024))
                        Text("2 GB").tag(Int64(2 * 1024 * 1024 * 1024))
                        Text(l10n.unlimitedLabel).tag(Int64(0))
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }

                Divider()

                HStack {
                    Text(l10n.autoExpireLabel)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.autoExpireDays },
                        set: { val in store.updateSettings { $0.autoExpireDays = val } }
                    )) {
                        Text(l10n.neverLabel).tag(0)
                        Text("7 \(l10n.daysUnit)").tag(7)
                        Text("30 \(l10n.daysUnit)").tag(30)
                        Text("90 \(l10n.daysUnit)").tag(90)
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }

                Divider()

                HStack {
                    Text(l10n.maxCaptureImageSize)
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.maxCaptureImageBytes },
                        set: { val in store.updateSettings { $0.maxCaptureImageBytes = val } }
                    )) {
                        Text("10 MB").tag(10 * 1024 * 1024)
                        Text("25 MB").tag(25 * 1024 * 1024)
                        Text("50 MB").tag(50 * 1024 * 1024)
                        Text("100 MB").tag(100 * 1024 * 1024)
                        Text(l10n.unlimitedLabel).tag(0)
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(l10n.storageUsageLabel)
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: store.diskUsageBytes, countStyle: .file))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 12) {
                        Text("\(l10n.uncuratedCacheLabel): \(l10n.itemCountLabel(store.storageBreakdown.uncuratedCount)) · \(ByteCountFormatter.string(fromByteCount: store.storageBreakdown.uncuratedBytes, countStyle: .file))")
                        Spacer()
                        Text("\(l10n.protectedCuratedLabel): \(l10n.itemCountLabel(store.storageBreakdown.curatedCount)) · \(ByteCountFormatter.string(fromByteCount: store.storageBreakdown.curatedBytes, countStyle: .file))")
                    }
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        Spacer()
                        Button(l10n.runCleanupNow) {
                            store.runAutoCleanupNow()
                        }
                        .controlSize(.small)

                        Button(l10n.clearHistory, role: .destructive) {
                            showClearConfirm = true
                        }
                        .controlSize(.small)
                    }
                }
            }

            if store.pasteboardAccessState != .unsupported {
                settingsCard {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n.pasteboardAccessLabel)
                                .font(.system(size: 12.5, weight: .medium))
                            Text(l10n.pasteboardAccessHint)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Button(l10n.openSettingsButton) {
                            store.openPasteboardSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }

            settingsCard {
                Toggle(isOn: Binding(
                    get: { store.settings.ignoreConcealedContent },
                    set: { val in store.updateSettings { $0.ignoreConcealedContent = val } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.ignorePasswordsLabel)
                            .font(.system(size: 12.5, weight: .medium))
                        Text(l10n.ignorePasswordsDesc)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                Text(l10n.ignoredAppsLabel)
                    .font(.system(size: 12, weight: .semibold))

                HStack(spacing: 8) {
                    TextField(l10n.addIgnoredAppPlaceholder, text: $newIgnoredBundleID)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    Button(l10n.addButton) {
                        let cleaned = newIgnoredBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleaned.isEmpty else { return }
                        store.updateSettings { s in
                            if !s.ignoredBundleIDs.contains(cleaned) {
                                s.ignoredBundleIDs.append(cleaned)
                            }
                        }
                        newIgnoredBundleID = ""
                    }
                    .controlSize(.small)
                    .disabled(newIgnoredBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                VStack(spacing: 4) {
                    ForEach(store.settings.ignoredBundleIDs, id: \.self) { bundleID in
                        HStack {
                            Text(bundleID)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                store.updateSettings { s in
                                    s.ignoredBundleIDs.removeAll { $0 == bundleID }
                                }
                            } label: {
                                Image(systemName: "minus.circle")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.7)
        )
    }
}

// MARK: - Inline Carbon Hotkey Recorder

private struct HotkeyRecorderControl: View {
    @Binding var config: HotkeyConfig
    let l10n: L10n
    var onBeginRecording: (() -> Void)? = nil
    var onEndRecording: (() -> Void)? = nil

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            if isRecording {
                stopRecording()
            } else {
                startRecording()
            }
        } label: {
            Text(isRecording ? l10n.hotkeyRecordHint : config.displayString)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(isRecording ? Color.accentColor : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isRecording ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isRecording ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        isRecording = true
        onBeginRecording?()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape cancels
                stopRecording()
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            var carbonMods: UInt32 = 0
            if flags.contains(.command) { carbonMods |= HotkeyConfig.cmdFlag }
            if flags.contains(.shift) { carbonMods |= HotkeyConfig.shiftFlag }
            if flags.contains(.option) { carbonMods |= HotkeyConfig.optionFlag }
            if flags.contains(.control) { carbonMods |= HotkeyConfig.controlFlag }

            let candidate = HotkeyConfig(keyCode: UInt32(event.keyCode), modifiers: carbonMods)
            if candidate.isValid {
                config = candidate
                stopRecording()
            }
            return nil
        }
    }

    private func stopRecording() {
        let wasRecording = isRecording
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        if wasRecording {
            onEndRecording?()
        }
    }
}
