import AppKit
import SwiftClipCore
import SwiftUI

public enum ToastStyle: Equatable, Sendable {
    case success
    case info
    case warning
}

private final class NonActivatingClipPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class FloatingToastPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
public final class FloatingPanelController: NSObject, NSWindowDelegate {
    private let store: AppStore
    private var panel: NonActivatingClipPanel?
    private var keyMonitor: Any?
    private var clickOutsideMonitor: Any?
    private var previousFrontmostApp: NSRunningApplication?

    private var toastPanel: FloatingToastPanel?
    private var toastHideWorkItem: DispatchWorkItem?

    public init(store: AppStore) {
        self.store = store
        super.init()
    }

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public func toggle(anchorStatusButton: NSStatusBarButton? = nil) {
        if isVisible {
            hide()
        } else {
            show(anchorStatusButton: anchorStatusButton)
        }
    }

    public func show(anchorStatusButton: NSStatusBarButton? = nil) {
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousFrontmostApp = frontmost
        }

        store.preparePanelForShow()
        let panel = ensurePanel()
        updatePanelSize(panel)
        positionPanel(panel, anchorStatusButton: anchorStatusButton)

        panel.alphaValue = 0.0
        panel.orderFrontRegardless()
        panel.makeKey()
        focusSearchTextField(in: panel)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.11
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }

        installKeyMonitor()
        installClickOutsideMonitor()
    }

    private func focusSearchTextField(in panel: NSPanel) {
        DispatchQueue.main.async {
            if let textField = Self.findFirstEditableTextField(in: panel.contentView) {
                panel.makeFirstResponder(textField)
            }
        }
    }

    private static func findFirstEditableTextField(in view: NSView?) -> NSTextField? {
        guard let view else { return nil }
        if let tf = view as? NSTextField, tf.isEditable, tf.isEnabled, !tf.isHidden {
            return tf
        }
        for sub in view.subviews {
            if let found = findFirstEditableTextField(in: sub) {
                return found
            }
        }
        return nil
    }

    public func hide(restorePreviousApp: Bool = true) {
        removeKeyMonitor()
        removeClickOutsideMonitor()
        store.quickTagItemID = nil
        store.activeModal = nil
        panel?.orderOut(nil)

        if restorePreviousApp, let prev = previousFrontmostApp, !prev.isTerminated {
            if prev.bundleIdentifier != Bundle.main.bundleIdentifier {
                prev.activate(options: [])
            }
        }
    }

    public func updatePanelSizeForPreviewToggle() {
        guard let panel, panel.isVisible else { return }
        let targetSize = desiredPanelSize()
        var frame = panel.frame
        let centerX = frame.midX
        frame.size = targetSize
        frame.origin.x = centerX - targetSize.width / 2
        if let screen = panel.screen ?? NSScreen.main {
            frame = clampedFrame(frame, to: screen.visibleFrame)
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(frame, display: true)
        }
    }

    public func showToast(_ message: String, style: ToastStyle = .success, duration: TimeInterval = 1.4) {
        toastHideWorkItem?.cancel()

        let iconName: String
        let iconColor: Color
        switch style {
        case .success:
            iconName = "checkmark.circle.fill"
            iconColor = Color(nsColor: .systemGreen)
        case .info:
            iconName = "arrow.down.circle.fill"
            iconColor = Color.accentColor
        case .warning:
            iconName = "exclamationmark.triangle.fill"
            iconColor = Color(nsColor: .systemOrange)
        }

        let hosting = NSHostingView(
            rootView: HStack(spacing: 7) {
                Image(systemName: iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(iconColor)
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                ZStack {
                    VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                }
                .clipShape(Capsule(style: .continuous))
            )
        )
        let fitting = hosting.fittingSize
        let size = NSSize(width: max(160, fitting.width + 8), height: max(34, fitting.height + 4))

        let toast: FloatingToastPanel
        if let existing = toastPanel {
            toast = existing
        } else {
            let created = FloatingToastPanel(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.nonactivatingPanel, .borderless],
                backing: .buffered,
                defer: false
            )
            created.isFloatingPanel = true
            created.level = .statusBar
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.ignoresMouseEvents = true
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            toastPanel = created
            toast = created
        }

        toast.contentView = hosting
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let origin = NSPoint(
                x: visible.midX - size.width / 2,
                y: visible.maxY - size.height - 22
            )
            toast.setFrame(NSRect(origin: origin, size: size), display: true)
        }

        toast.alphaValue = 0
        toast.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            toast.animator().alphaValue = 1
        }

        let hideWork = DispatchWorkItem { [weak self] in
            guard let panel = self?.toastPanel else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.22
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
            })
        }
        toastHideWorkItem = hideWork
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: hideWork)
    }

    // MARK: - Panel Setup

    private func desiredPanelSize() -> NSSize {
        store.settings.showPreviewPane
            ? NSSize(width: 740, height: 478)
            : NSSize(width: 480, height: 478)
    }

    private func ensurePanel() -> NonActivatingClipPanel {
        if let existing = panel {
            return existing
        }
        let size = desiredPanelSize()
        let created = NonActivatingClipPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        // Use .floating (strictly below .popUpMenu) so native macOS context menus, submenus,
        // and Pinyin IME candidate windows ALWAYS float cleanly above without z-fighting flicker.
        created.level = .floating
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = true
        // Keep false so double-clicking rows inside the panel is never intercepted as a window drag.
        created.isMovableByWindowBackground = false
        created.hidesOnDeactivate = false
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        created.delegate = self

        let rootView = ClipboardPanelView(
            store: store,
            onTogglePreviewSize: { [weak self] in
                self?.updatePanelSizeForPreviewToggle()
            },
            onDismiss: { [weak self] in
                self?.hide()
            }
        )
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.autoresizingMask = [.width, .height]
        created.contentView = hostingView

        panel = created
        return created
    }

    private func updatePanelSize(_ panel: NSPanel) {
        let desired = desiredPanelSize()
        if panel.frame.size != desired {
            panel.setContentSize(desired)
        }
    }

    private func positionPanel(_ panel: NSPanel, anchorStatusButton: NSStatusBarButton?) {
        let size = panel.frame.size
        let mouseLocation = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main
        guard let visible = activeScreen?.visibleFrame else {
            panel.center()
            return
        }

        let proposedOrigin: NSPoint
        switch store.settings.panelPosition {
        case .center:
            proposedOrigin = NSPoint(
                x: visible.midX - size.width / 2,
                y: visible.minY + (visible.height - size.height) * 0.62
            )
        case .nearCursor:
            proposedOrigin = NSPoint(
                x: mouseLocation.x - size.width * 0.3,
                y: mouseLocation.y - size.height - 14
            )
        case .menuBar:
            if let button = anchorStatusButton, let buttonWindow = button.window {
                let rect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
                proposedOrigin = NSPoint(
                    x: rect.midX - size.width / 2,
                    y: rect.minY - size.height - 8
                )
            } else {
                proposedOrigin = NSPoint(
                    x: visible.midX - size.width / 2,
                    y: visible.maxY - size.height - 10
                )
            }
        }

        let clamped = clampedFrame(NSRect(origin: proposedOrigin, size: size), to: visible)
        panel.setFrame(clamped, display: true)
    }

    private func clampedFrame(_ rect: NSRect, to visible: NSRect) -> NSRect {
        let margin: CGFloat = 12
        var r = rect
        r.origin.x = max(visible.minX + margin, min(r.origin.x, visible.maxX - r.width - margin))
        r.origin.y = max(visible.minY + margin, min(r.origin.y, visible.maxY - r.height - margin))
        return r
    }

    // MARK: - NSWindowDelegate

    public func windowDidResignKey(_ notification: Notification) {
        // Keep panel open while user is inside an inline modal sheet
        if store.activeModal != nil { return }
        hide(restorePreviousApp: false)
    }

    // MARK: - Zero-Latency Keyboard & Outside-Click Monitors

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.panel, panel.isVisible, event.window === panel else {
                return event
            }
            return self.handlePanelKeyDown(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    private func installClickOutsideMonitor() {
        removeClickOutsideMonitor()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                if self.store.activeModal != nil { return }
                if !panel.frame.contains(NSEvent.mouseLocation) {
                    self.hide(restorePreviousApp: false)
                }
            }
        }
    }

    private func removeClickOutsideMonitor() {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }

    private func handlePanelKeyDown(_ event: NSEvent) -> Bool {
        // When user is typing inside the Add/Edit Snippet or Category sheet, only Escape closes modal.
        if store.activeModal != nil {
            if event.keyCode == 53 {
                store.activeModal = nil
                return true
            }
            return false
        }

        // Preserve native macOS IME composition (e.g. Chinese Pinyin candidate selection)
        if let editor = panel?.firstResponder as? NSTextView, editor.hasMarkedText() {
            return false
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = flags.contains(.command)
        let opt = flags.contains(.option)
        let shift = flags.contains(.shift)

        // When inline Quick-Tag bar is open: 1-9 toggle categories, Esc/Return closes it cleanly
        if store.quickTagItemID != nil {
            if event.keyCode == 53 || event.keyCode == 36 || event.keyCode == 76 {
                store.quickTagItemID = nil
                return true
            }
            if !cmd && !opt {
                let digitMap: [UInt16: Int] = [
                    18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8
                ]
                if let catIdx = digitMap[event.keyCode], store.toggleQuickTagCategoryAtIndex(catIdx) {
                    return true
                }
            }
        }

        // Escape: clear search first, then dismiss panel
        if event.keyCode == 53 {
            if !store.searchQuery.isEmpty || store.selectedKindFilter != nil {
                store.searchQuery = ""
                store.selectedKindFilter = nil
            } else {
                hide()
            }
            return true
        }

        // Arrow navigation
        if event.keyCode == 125 && !cmd { // Down
            store.selectNext()
            return true
        }
        if event.keyCode == 126 && !cmd { // Up
            store.selectPrevious()
            return true
        }

        // Return / Numpad Enter: Paste (⌥↩ = Plain Text, ⇧↩ = Direct Unicode Typing)
        if (event.keyCode == 36 || event.keyCode == 76) && !cmd {
            if shift && !opt {
                store.typeSelectedDirectly()
            } else {
                store.pasteSelected(forcePlainText: opt, copyOnly: false)
            }
            return true
        }

        // Tab / Shift+Tab: Cycle Categories
        if event.keyCode == 48 && !cmd && !opt {
            store.cycleFilter(forward: !shift)
            return true
        }

        // Command shortcuts
        if cmd {
            // ⌘1 – ⌘9: Instant Quick Paste
            let numberKeyCodes: [UInt16: Int] = [
                18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8
            ]
            if let index = numberKeyCodes[event.keyCode] {
                store.pasteAtIndex(index, forcePlainText: opt)
                return true
            }

            switch event.keyCode {
            case 3: // ⌘F: Toggle Favorite
                store.toggleFavoriteSelected()
                return true
            case 5: // ⌘G: Toggle Inline Quick-Categorize Bar
                store.toggleQuickTagForSelected()
                return true
            case 51: // ⌘⌫: Delete Selected
                store.deleteSelected()
                return true
            case 6: // ⌘Z: Undo delete (only when search field is empty)
                if store.searchQuery.isEmpty && store.canUndoDelete {
                    store.undoLastDelete()
                    return true
                }
            case 34: // ⌘I: Toggle Preview Pane
                store.updateSettings { $0.showPreviewPane.toggle() }
                updatePanelSizeForPreviewToggle()
                return true
            case 43: // ⌘,: Settings
                hide(restorePreviousApp: false)
                store.onRequestOpenSettings?()
                return true
            case 45: // ⌘N: New Reusable Snippet
                let preselected: UUID?
                if case .category(let cid) = store.selectedFilter {
                    preselected = cid
                } else {
                    preselected = nil
                }
                store.activeModal = .newSnippet(preselectedCategoryID: preselected)
                return true
            case 31: // ⌘O: Open Link or Reveal File
                store.openSelectedTarget()
                return true
            case 14: // ⌘E: Edit Selected Item
                if let item = store.selectedItem, item.kind != .image && item.kind != .file {
                    store.activeModal = .editItem(item)
                    return true
                }
            case 38: // ⌘J: Toggle Item in Sequential Paste Queue
                store.toggleQueueSelected()
                return true
            case 15: // ⌘R: Copy OCR Text from Selected Image
                if let item = store.selectedItem, item.kind == .image {
                    store.copyOCRText(for: item, autoPaste: opt)
                    return true
                }
            case 123: // ⌘←: Previous Category
                store.cycleFilter(forward: false)
                return true
            case 124: // ⌘→: Next Category
                store.cycleFilter(forward: true)
                return true
            case 8: // ⌘C: Copy Only (only when search field has no text selection)
                if let editor = panel?.firstResponder as? NSTextView, editor.selectedRange().length > 0 {
                    return false
                }
                store.pasteSelected(forcePlainText: opt, copyOnly: true)
                return true
            default:
                break
            }
        }

        return false
    }
}
