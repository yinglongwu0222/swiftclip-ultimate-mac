import AppKit
import Combine
import SwiftClipCore
import SwiftUI

@main
@MainActor
public final class SwiftClipAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var store: AppStore!
    private var panelController: FloatingPanelController!
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []

    public static func main() {
        let app = NSApplication.shared
        let delegate = SwiftClipAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let store = AppStore()
        self.store = store
        self.panelController = FloatingPanelController(store: store)

        store.onRequestTogglePanel = { [weak self] in
            self?.panelController.toggle(anchorStatusButton: self?.statusItem?.button)
        }
        store.onRequestHidePanel = { [weak self] in
            self?.panelController.hide(restorePreviousApp: true)
        }
        store.onRequestOpenSettings = { [weak self] in
            self?.openSettingsWindow()
        }
        store.onShowFloatingToast = { [weak self] message, style, duration in
            self?.panelController.showToast(message, style: style, duration: duration)
        }
        store.onShowUpdateAlert = { [weak self] release in
            self?.presentUpdateAvailableAlert(release: release)
        }

        setupMenuBarItem()
        observeStoreVisuals()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.show(anchorStatusButton: statusItem?.button)
        return true
    }

    private func setupMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            updateStatusIcon(button: button, capturedFlash: false)
            button.target = self
            button.action = #selector(handleStatusBarClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    private func observeStoreVisuals() {
        store.$lastCapturePulse
            .dropFirst()
            .sink { [weak self] _ in
                guard let self, let button = self.statusItem?.button else { return }
                self.updateStatusIcon(button: button, capturedFlash: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    self.updateStatusIcon(button: button, capturedFlash: false)
                }
            }
            .store(in: &cancellables)

        store.$isMonitoringPaused
            .sink { [weak self] _ in
                guard let self, let button = self.statusItem?.button else { return }
                self.updateStatusIcon(button: button, capturedFlash: false)
            }
            .store(in: &cancellables)
    }

    private func updateStatusIcon(button: NSStatusBarButton, capturedFlash: Bool) {
        let symbolName: String
        if store.isMonitoringPaused {
            symbolName = "clipboard"
        } else if capturedFlash {
            symbolName = "doc.on.clipboard.fill"
        } else {
            symbolName = "doc.on.clipboard"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "SwiftClip")
        image?.isTemplate = true
        button.image = image
        button.alphaValue = store.isMonitoringPaused ? 0.5 : 1.0
        button.toolTip = "SwiftClip (\(store.settings.hotkey.displayString))"
    }

    @objc private func handleStatusBarClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || (event?.modifierFlags.contains(.control) == true)
            || (event?.modifierFlags.contains(.option) == true)

        if isRightClick {
            showStatusMenu(from: sender)
        } else {
            panelController.toggle(anchorStatusButton: sender)
        }
    }

    private func showStatusMenu(from button: NSStatusBarButton) {
        let l10n = store.l10n
        let menu = NSMenu()
        menu.delegate = self

        let openItem = NSMenuItem(
            title: "\(l10n.showClipboard)  (\(store.settings.hotkey.displayString))",
            action: #selector(menuOpenClipboard),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let snippetItem = NSMenuItem(
            title: l10n.newSnippet,
            action: #selector(menuNewSnippet),
            keyEquivalent: ""
        )
        snippetItem.target = self
        menu.addItem(snippetItem)

        let autoQueueItem = NSMenuItem(
            title: "\(l10n.autoQueueMode)\(store.pasteQueueIDs.isEmpty ? "" : " (\(store.pasteQueueIDs.count))")",
            action: #selector(menuToggleAutoQueue),
            keyEquivalent: ""
        )
        autoQueueItem.state = store.isAutoQueueEnabled ? .on : .off
        autoQueueItem.target = self
        menu.addItem(autoQueueItem)

        if !store.pasteQueueIDs.isEmpty {
            let pasteNextItem = NSMenuItem(
                title: "\(l10n.pasteNextInQueue)  (\(store.settings.queuePasteHotkey.displayString))",
                action: #selector(menuPasteNextQueue),
                keyEquivalent: ""
            )
            pasteNextItem.target = self
            menu.addItem(pasteNextItem)
        }

        menu.addItem(.separator())

        let pauseItem = NSMenuItem(
            title: store.isMonitoringPaused ? l10n.resumeMonitoring : l10n.pauseMonitoring,
            action: #selector(menuTogglePause),
            keyEquivalent: ""
        )
        pauseItem.target = self
        menu.addItem(pauseItem)

        if store.settings.iCloudSyncEnabled {
            let syncItem = NSMenuItem(
                title: l10n.syncNow,
                action: #selector(menuSyncNow),
                keyEquivalent: ""
            )
            syncItem.target = self
            menu.addItem(syncItem)
        }

        let clearItem = NSMenuItem(
            title: l10n.clearHistory,
            action: #selector(menuClearHistory),
            keyEquivalent: ""
        )
        clearItem.target = self
        menu.addItem(clearItem)

        menu.addItem(.separator())

        let updateTitle = store.availableRelease.map { l10n.downloadUpdateLabel($0.version) } ?? l10n.checkForUpdatesMenu
        let updateItem = NSMenuItem(
            title: updateTitle,
            action: #selector(menuCheckForUpdates),
            keyEquivalent: ""
        )
        updateItem.target = self
        menu.addItem(updateItem)

        let settingsItem = NSMenuItem(
            title: "\(l10n.settings)…",
            action: #selector(menuOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(
            title: l10n.quit,
            action: #selector(menuQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuOpenClipboard() {
        panelController.show(anchorStatusButton: statusItem?.button)
    }

    @objc private func menuNewSnippet() {
        panelController.show(anchorStatusButton: statusItem?.button)
        store.activeModal = .newSnippet(preselectedCategoryID: nil)
    }

    @objc private func menuTogglePause() {
        store.isMonitoringPaused.toggle()
    }

    @objc private func menuToggleAutoQueue() {
        store.isAutoQueueEnabled.toggle()
    }

    @objc private func menuPasteNextQueue() {
        store.pasteNextInQueue()
    }

    @objc private func menuSyncNow() {
        store.triggerManualSync()
    }

    @objc private func menuClearHistory() {
        store.clearUnfavoritedHistory()
    }

    @objc private func menuCheckForUpdates() {
        if store.availableRelease != nil {
            store.openReleasesPage()
        } else {
            store.focusGeneralTabToken &+= 1
            openSettingsWindow()
            store.checkForUpdates()
        }
    }

    private func presentUpdateAvailableAlert(release: AppRelease) {
        let l10n = store.l10n
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = l10n.updateAlertTitle(release.version)
        alert.informativeText = l10n.updateAlertMessage(current: store.currentAppVersion, latest: release.version)
        alert.addButton(withTitle: l10n.downloadUpdateLabel(release.version))
        alert.addButton(withTitle: l10n.updateLaterButton)
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            store.openReleasesPage()
        }
    }

    @objc private func menuOpenSettings() {
        openSettingsWindow()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    public func openSettingsWindow() {
        if let existing = settingsWindow {
            existing.title = "SwiftClip · \(store.l10n.settings)"
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView(store: store))
        let window = NSWindow(contentViewController: hosting)
        window.title = "SwiftClip · \(store.l10n.settings)"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        settingsWindow = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
