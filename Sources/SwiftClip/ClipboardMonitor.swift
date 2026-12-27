import AppKit
import Foundation
import SwiftClipCore

public final class ClipboardMonitor {
    public var onCapture: ((ClipItem) -> Void)?
    public var isPaused: Bool = false

    private let storage: ClipStorage
    private let deviceID: String
    public var settingsProvider: () -> ClipSettings

    private var timer: DispatchSourceTimer?
    private let processingQueue = DispatchQueue(label: "dev.yinglongwu.swiftclip.monitor", qos: .userInitiated)
    private var lastChangeCount: Int
    private var suppressedChangeCount: Int?

    public init(
        storage: ClipStorage,
        deviceID: String,
        settingsProvider: @escaping () -> ClipSettings
    ) {
        self.storage = storage
        self.deviceID = deviceID
        self.settingsProvider = settingsProvider
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    public func start() {
        stop()
        lastChangeCount = NSPasteboard.general.changeCount
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now() + .milliseconds(250), repeating: .milliseconds(250), leeway: .milliseconds(50))
        source.setEventHandler { [weak self] in
            self?.pollPasteboard()
        }
        source.resume()
        self.timer = source
    }

    public func stop() {
        timer?.cancel()
        timer = nil
    }

    public func suppressNextChangeCount(_ changeCount: Int) {
        suppressedChangeCount = changeCount
        lastChangeCount = changeCount
    }

    private func pollPasteboard() {
        let pasteboard = NSPasteboard.general
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        if isPaused { return }
        if suppressedChangeCount == currentCount {
            suppressedChangeCount = nil
            return
        }

        let settings = settingsProvider()
        let rawTypes = (pasteboard.types ?? []).map(\.rawValue)

        // Respect password managers and transient pasteboard markers
        if settings.ignoreConcealedContent && ContentClassifier.isSensitivePasteboard(types: rawTypes) {
            return
        }

        let frontApp = NSWorkspace.shared.frontmostApplication
        let bundleID = frontApp?.bundleIdentifier
        let appName = frontApp?.localizedName

        if let bundleID, settings.ignoredBundleIDs.contains(bundleID) {
            return
        }
        if bundleID == Bundle.main.bundleIdentifier {
            return
        }

        // Snapshot raw pasteboard payload synchronously on main (fast), then process/hash/save off-main.
        let fileURLs = (pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL])?.map(\.path) ?? []

        let stringVal = pasteboard.string(forType: .string)
        let rtfData = pasteboard.data(forType: .rtf)
        let htmlData = pasteboard.data(forType: .html)
        let pngData = pasteboard.data(forType: .png)
        let tiffData = pngData == nil ? pasteboard.data(forType: .tiff) : nil

        let storage = self.storage
        let deviceID = self.deviceID
        let maxCaptureImageBytes = settings.maxCaptureImageBytes

        processingQueue.async { [weak self] in
            guard let item = Self.buildClipItem(
                filePaths: fileURLs,
                stringVal: stringVal,
                rtfData: rtfData,
                htmlData: htmlData,
                pngData: pngData,
                tiffData: tiffData,
                sourceAppName: appName,
                sourceBundleID: bundleID,
                deviceID: deviceID,
                maxCaptureImageBytes: maxCaptureImageBytes,
                storage: storage
            ) else {
                return
            }

            DispatchQueue.main.async {
                self?.onCapture?(item)
            }
        }
    }

    private static func buildClipItem(
        filePaths: [String],
        stringVal: String?,
        rtfData: Data?,
        htmlData: Data?,
        pngData: Data?,
        tiffData: Data?,
        sourceAppName: String?,
        sourceBundleID: String?,
        deviceID: String,
        maxCaptureImageBytes: Int,
        storage: ClipStorage
    ) -> ClipItem? {
        let now = Date()

        // 1. Files copied in Finder
        if !filePaths.isEmpty {
            let canonical = filePaths.joined(separator: "\n")
            let hash = ContentClassifier.sha256Hex("file:\(canonical)")
            return ClipItem(
                contentHash: hash,
                kind: .file,
                text: canonical,
                byteSize: canonical.utf8.count,
                filePaths: filePaths,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                createdAt: now,
                lastUsedAt: now,
                updatedAt: now,
                originDeviceID: deviceID
            )
        }

        // 2. Images (when no meaningful text accompanies or explicit screenshot/image copy)
        if let rawImageData = pngData ?? tiffData, (stringVal == nil || stringVal?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true) {
            let normalizedPNG: Data
            var width: Int?
            var height: Int?

            if let bitmap = NSBitmapImageRep(data: rawImageData) {
                width = bitmap.pixelsWide
                height = bitmap.pixelsHigh
                if pngData != nil {
                    normalizedPNG = rawImageData
                } else if let converted = bitmap.representation(using: .png, properties: [:]) {
                    normalizedPNG = converted
                } else {
                    normalizedPNG = rawImageData
                }
            } else {
                normalizedPNG = rawImageData
            }

            // Respect configurable local image capture cap (0 = unlimited, default 50 MB)
            if maxCaptureImageBytes > 0 && normalizedPNG.count > maxCaptureImageBytes {
                return nil
            }
            let blobHash = storage.writeBlob(normalizedPNG)
            return ClipItem(
                contentHash: "img:\(blobHash)",
                kind: .image,
                imageBlobHash: blobHash,
                imageWidth: width,
                imageHeight: height,
                byteSize: normalizedPNG.count,
                sourceAppName: sourceAppName,
                sourceBundleID: sourceBundleID,
                createdAt: now,
                lastUsedAt: now,
                updatedAt: now,
                originDeviceID: deviceID
            )
        }

        // 3. Text / Rich Text / Link / Color
        guard let text = stringVal, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        var rtfHash: String?
        if let rtfData, rtfData.count <= 2 * 1024 * 1024 {
            rtfHash = storage.writeBlob(rtfData)
        }
        var htmlHash: String?
        if let htmlData, htmlData.count <= 2 * 1024 * 1024 {
            htmlHash = storage.writeBlob(htmlData)
        }

        let hasRich = (rtfHash != nil || htmlHash != nil)
        let classified = ContentClassifier.classifyText(text, hasRichData: hasRich)
        let contentHash = ContentClassifier.sha256Hex("txt:\(text)")

        return ClipItem(
            contentHash: contentHash,
            kind: classified.kind,
            text: text,
            richDataBlobHash: rtfHash,
            htmlBlobHash: htmlHash,
            byteSize: text.utf8.count,
            colorHex: classified.colorHex,
            sourceAppName: sourceAppName,
            sourceBundleID: sourceBundleID,
            createdAt: now,
            lastUsedAt: now,
            updatedAt: now,
            originDeviceID: deviceID
        )
    }
}
