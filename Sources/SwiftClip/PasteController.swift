import AppKit
import ApplicationServices
import Carbon
import Foundation
import SwiftClipCore

public enum PasteController {
    public static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public static func requestAccessibilityPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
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

        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cgSessionEventTap)
        usleep(12_000)
        keyUp.post(tap: .cgSessionEventTap)
    }
}
