import AppKit
import ApplicationServices
import Carbon
import Foundation
import SwiftClipCore

public enum PasteboardAccessState: Equatable, Sendable {
    case unsupported
    case allowed
    case askOrDefault
    case denied
}

public enum PasteController {
    public static var usesProtectionOverrideSettingsName: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    }

    public static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public static func pasteboardAccessState() -> PasteboardAccessState {
        let minVersion = OperatingSystemVersion(majorVersion: 15, minorVersion: 4, patchVersion: 0)
        guard ProcessInfo.processInfo.isOperatingSystemAtLeast(minVersion) else {
            return .unsupported
        }
        let pb = NSPasteboard.general
        let selector = NSSelectorFromString("accessBehavior")
        guard pb.responds(to: selector),
              let raw = (pb.value(forKey: "accessBehavior") as? NSNumber)?.intValue else {
            return .unsupported
        }
        switch raw {
        case 2: return .allowed
        case 3: return .denied
        default: return .askOrDefault
        }
    }

    public static func requestAccessibilityPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openAccessibilitySettings()
    }

    public static func openAccessibilitySettings() {
        openPrivacyPane(anchor: "Privacy_Accessibility")
    }

    public static func openPasteboardSettings() {
        openPrivacyPane(anchor: "Privacy_Pasteboard")
    }

    public static func revealAppInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    private static func openPrivacyPane(anchor: String) {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)",
            "x-apple.systempreferences:com.apple.preference.security?\(anchor)"
        ]
        for raw in candidates {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    @discardableResult
    public static func writePlainTextToPasteboard(_ text: String) -> Int {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        return pb.changeCount
    }

    @discardableResult
    public static func writeToPasteboard(
        item: ClipItem,
        storage: ClipStorage,
        asPlainText: Bool,
        textOverride: String? = nil
    ) -> Int {
        let pb = NSPasteboard.general
        pb.clearContents()

        if let textOverride {
            pb.setString(textOverride, forType: .string)
            return pb.changeCount
        }

        switch item.kind {
        case .image:
            if let hash = item.imageBlobHash, let data = storage.readBlob(hash: hash) {
                pb.setData(data, forType: .png)
                if let image = NSImage(data: data), let tiff = image.tiffRepresentation {
                    pb.setData(tiff, forType: .tiff)
                }
            } else if let text = item.text {
                pb.setString(text, forType: .string)
            }

        case .file:
            if asPlainText {
                pb.setString(item.filePaths.joined(separator: "\n"), forType: .string)
            } else {
                let urls = item.filePaths.map { NSURL(fileURLWithPath: $0) }
                pb.writeObjects(urls)
                pb.setString(item.filePaths.joined(separator: "\n"), forType: .string)
            }

        case .richText:
            if asPlainText {
                if let text = item.text {
                    pb.setString(text, forType: .string)
                }
            } else {
                if let rtfHash = item.richDataBlobHash, let rtfData = storage.readBlob(hash: rtfHash) {
                    pb.setData(rtfData, forType: .rtf)
                }
                if let htmlHash = item.htmlBlobHash, let htmlData = storage.readBlob(hash: htmlHash) {
                    pb.setData(htmlData, forType: .html)
                }
                if let text = item.text {
                    pb.setString(text, forType: .string)
                }
            }

        case .text, .link, .color:
            if let text = item.text {
                pb.setString(text, forType: .string)
            }
        }

        return pb.changeCount
    }

    public static func synthesizeCommandV() {
        guard isAccessibilityTrusted() else { return }

        DispatchQueue.global(qos: .userInteractive).async {
            guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
            // Prevent macOS from suppressing synthetic keystrokes right after a mouse double-click
            source.localEventsSuppressionInterval = 0.0

            let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: true)
            let vDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true)
            let vUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
            let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: false)

            cmdDown?.flags = .maskCommand
            vDown?.flags = .maskCommand
            vUp?.flags = .maskCommand
            cmdUp?.flags = []

            cmdDown?.post(tap: .cghidEventTap)
            usleep(6_000)
            vDown?.post(tap: .cghidEventTap)
            usleep(16_000)
            vUp?.post(tap: .cghidEventTap)
            usleep(6_000)
            cmdUp?.post(tap: .cghidEventTap)
        }
    }

    /// Directly types arbitrary Unicode text (Chinese, English, emoji, newlines) via CoreGraphics
    /// key events — works even in web/password/form input fields that block ⌘V pasting.
    public static func synthesizeUnicodeTyping(_ text: String) {
        guard isAccessibilityTrusted(), !text.isEmpty else { return }
        DispatchQueue.global(qos: .userInteractive).async {
            guard let source = CGEventSource(stateID: .hidSystemState) else { return }
            let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            let lines = normalized.components(separatedBy: "\n")

            for (lineIndex, line) in lines.enumerated() {
                if !line.isEmpty {
                    let utf16 = Array(line.utf16)
                    let chunkSize = 16
                    var offset = 0
                    while offset < utf16.count {
                        let end = min(offset + chunkSize, utf16.count)
                        var chunk = Array(utf16[offset..<end])
                        if let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                           let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                            down.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                            up.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                            down.post(tap: .cgSessionEventTap)
                            up.post(tap: .cgSessionEventTap)
                        }
                        usleep(4_000)
                        offset = end
                    }
                }
                if lineIndex < lines.count - 1 {
                    if let retDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Return), keyDown: true),
                       let retUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Return), keyDown: false) {
                        retDown.post(tap: .cgSessionEventTap)
                        retUp.post(tap: .cgSessionEventTap)
                        usleep(6_000)
                    }
                }
            }
        }
    }
}
