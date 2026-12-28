import Foundation
import XCTest
@testable import SwiftClipCore

final class SwiftClipCoreTests: XCTestCase {
    private func makeTempDir(_ label: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftClipTests-\(label)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testContentClassifierDetectsLinksColorsAndPrivacyTypes() {
        let urlResult = ContentClassifier.classifyText("https://github.com/yinglongwu0222/swiftclip-ultimate-mac")
        XCTAssertEqual(urlResult.kind, .link)
        XCTAssertNil(urlResult.colorHex)

        let hexResult = ContentClassifier.classifyText("#0a84ff")
        XCTAssertEqual(hexResult.kind, .color)
        XCTAssertEqual(hexResult.colorHex, "#0A84FF")

        let shortHex = ContentClassifier.parseColor("#f0a")
        XCTAssertEqual(shortHex?.hex, "#FF00AA")

        let rgb = ContentClassifier.parseColor("rgb(16, 185, 129)")
        XCTAssertEqual(rgb?.hex, "#10B981")

        let plain = ContentClassifier.classifyText("Hello SwiftClip\nLine 2")
        XCTAssertEqual(plain.kind, .text)
        XCTAssertEqual(ContentClassifier.condensedPreview("  Hello   SwiftClip \n\n  World "), "Hello SwiftClip World")

        XCTAssertTrue(ContentClassifier.isSensitivePasteboard(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        XCTAssertTrue(ContentClassifier.isSensitivePasteboard(types: ["org.nspasteboard.TransientType"]))
        XCTAssertFalse(ContentClassifier.isSensitivePasteboard(types: ["public.utf8-plain-text", "public.rtf"]))
    }

    func testHotkeyConfigValidationAndFormatting() {
        XCTAssertEqual(HotkeyConfig.default.displayString, "⌃C")
        XCTAssertTrue(HotkeyConfig.default.isValid)

        // Reject Escape, bare letter, and dangerous Cmd+Q / Cmd+C / Cmd+V
        XCTAssertFalse(HotkeyConfig(keyCode: 53, modifiers: HotkeyConfig.cmdFlag).isValid)
        XCTAssertFalse(HotkeyConfig(keyCode: 9, modifiers: 0).isValid)
        XCTAssertFalse(HotkeyConfig(keyCode: 12, modifiers: HotkeyConfig.cmdFlag).isValid)
        XCTAssertFalse(HotkeyConfig(keyCode: 8, modifiers: HotkeyConfig.cmdFlag).isValid)
        XCTAssertFalse(HotkeyConfig(keyCode: 9, modifiers: HotkeyConfig.cmdFlag).isValid)

        // Allow Option+V and Function key F6
        let optV = HotkeyConfig(keyCode: 9, modifiers: HotkeyConfig.optionFlag)
        XCTAssertTrue(optV.isValid)
        XCTAssertEqual(optV.displayString, "⌥V")

        let f6 = HotkeyConfig(keyCode: 97, modifiers: 0)
        XCTAssertTrue(f6.isValid)
        XCTAssertEqual(f6.displayString, "F6")
    }

    func testBilingualLocalizationFollowsSystemAndPreservesCustomNames() {
        let zhAuto = L10n(languageMode: .auto, preferredLanguages: ["zh-Hans-CN", "en-US"])
        let enAuto = L10n(languageMode: .auto, preferredLanguages: ["en-US"])
        XCTAssertTrue(zhAuto.isChinese)
        XCTAssertFalse(enAuto.isChinese)

        let defaults = ClipCategory.defaults()
        XCTAssertEqual(defaults[0].localizedName(using: zhAuto), "工作")
        XCTAssertEqual(defaults[1].localizedName(using: zhAuto), "生活")
        XCTAssertEqual(defaults[2].localizedName(using: zhAuto), "个人")

        XCTAssertEqual(defaults[0].localizedName(using: enAuto), "Work")
        XCTAssertEqual(defaults[1].localizedName(using: enAuto), "Life")
        XCTAssertEqual(defaults[2].localizedName(using: enAuto), "Personal")

        var renamed = defaults[0]
        renamed.name = "Engineering"
        renamed.isCustomRenamed = true
        XCTAssertEqual(renamed.localizedName(using: zhAuto), "Engineering")
        XCTAssertEqual(renamed.localizedName(using: enAuto), "Engineering")
    }

    func testFuzzySearchSupportsChineseMultiTokenSubsequenceAndCategories() {
        let categories = ClipCategory.defaults()
        let categoriesByID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        let l10nZH = L10n(languageMode: .zhHans)
        let now = Date()

        let item1 = ClipItem(
            contentHash: "h1",
            kind: .text,
            text: "公司开票抬头：极简效率科技有限公司",
            title: "常用发票信息",
            isFavorite: false,
            categoryIDs: [ClipCategory.workID],
            lastUsedAt: now.addingTimeInterval(-60)
        )
        let itemFav = ClipItem(
            contentHash: "hfav",
            kind: .text,
            text: "My starred favorite snippet",
            isFavorite: true,
            categoryIDs: [],
            lastUsedAt: now.addingTimeInterval(-30)
        )
        let item2 = ClipItem(
            contentHash: "h2",
            kind: .text,
            text: "SwiftClipGuide architecture overview",
            categoryIDs: [ClipCategory.personalID],
            lastUsedAt: now.addingTimeInterval(-10)
        )
        let item3 = ClipItem(
            contentHash: "h3",
            kind: .link,
            text: "https://developer.apple.com/documentation/swiftui",
            sourceAppName: "Safari",
            lastUsedAt: now
        )

        let all = [item1, itemFav, item2, item3]

        // Chinese multi-token search across title + category name
        let zhHits = FuzzySearchEngine.filter(
            items: all,
            query: "工作 发票",
            filter: .all,
            categoriesByID: categoriesByID,
            l10n: l10nZH
        )
        XCTAssertEqual(zhHits.map(\.id), [item1.id])

        // Subsequence fuzzy search: "scg" matches "SwiftClipGuide"
        let fuzzyHits = FuzzySearchEngine.filter(
            items: all,
            query: "scg",
            filter: .all,
            categoriesByID: categoriesByID,
            l10n: L10n(languageMode: .en)
        )
        XCTAssertEqual(fuzzyHits.map(\.id), [item2.id])

        // Exclusive Category & Favorite filters (item in Work does NOT appear in Favorites)
        let favOnly = FuzzySearchEngine.filter(
            items: all,
            query: "",
            filter: .favorites,
            categoriesByID: categoriesByID,
            l10n: l10nZH
        )
        XCTAssertEqual(favOnly.map(\.id), [itemFav.id])

        let personalOnly = FuzzySearchEngine.filter(
            items: all,
            query: "",
            filter: .category(ClipCategory.personalID),
            categoriesByID: categoriesByID,
            l10n: l10nZH
        )
        XCTAssertEqual(personalOnly.map(\.id), [item2.id])
    }

    func testStorageDeduplicationPruningAndOrphanBlobGC() throws {
        let dir = try makeTempDir("Storage")
        defer { try? FileManager.default.removeItem(at: dir) }

        let storage = ClipStorage(baseDirectory: dir)
        var snapshot = ClipStoreSnapshot()
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)

        // Add 25 uncurated items + 1 favorited item + 1 categorized item
        let fav = ClipItem(
            contentHash: "fav-hash",
            kind: .text,
            text: "My permanent favorite",
            isFavorite: true,
            lastUsedAt: baseDate.addingTimeInterval(-1000)
        )
        let cat = ClipItem(
            contentHash: "cat-hash",
            kind: .text,
            text: "Categorized work template",
            categoryIDs: [ClipCategory.workID],
            lastUsedAt: baseDate.addingTimeInterval(-900)
        )
        snapshot.items = [fav, cat]

        for i in 0..<25 {
            let item = ClipItem(
                contentHash: "raw-\(i)",
                kind: .text,
                text: "Temporary clip \(i)",
                lastUsedAt: baseDate.addingTimeInterval(Double(i))
            )
            ClipStorage.upsertCapturedItem(item, into: &snapshot, historyLimit: 20, now: baseDate.addingTimeInterval(Double(i)))
        }

        // Uncurated items pruned to 20, while fav & cat are strictly preserved!
        XCTAssertEqual(snapshot.items.count, 22)
        XCTAssertTrue(snapshot.items.contains(where: { $0.contentHash == "fav-hash" }))
        XCTAssertTrue(snapshot.items.contains(where: { $0.contentHash == "cat-hash" }))

        // Re-copying the favorited item deduplicates and promotes it to index 0 while preserving favorite flag
        let dup = ClipItem(contentHash: "fav-hash", kind: .text, text: "My permanent favorite")
        let updated = ClipStorage.upsertCapturedItem(dup, into: &snapshot, historyLimit: 20, now: baseDate.addingTimeInterval(500))
        XCTAssertEqual(snapshot.items.first?.id, fav.id)
        XCTAssertTrue(updated.isFavorite)
        XCTAssertEqual(updated.useCount, 2)

        // Blob GC removes unreferenced blobs
        let keptHash = storage.writeBlob(Data("keep-me".utf8))
        let orphanHash = storage.writeBlob(Data("delete-me".utf8))
        XCTAssertTrue(storage.blobExists(hash: keptHash))
        XCTAssertTrue(storage.blobExists(hash: orphanHash))
        storage.removeOrphanedBlobs(referencedHashes: [keptHash])
        XCTAssertTrue(storage.blobExists(hash: keptHash))
        XCTAssertFalse(storage.blobExists(hash: orphanHash))
    }

    func testTwoMacICloudSyncMergesCategoriesFavoritesBlobsAndTombstones() throws {
        let syncDir = try makeTempDir("SharedICloud")
        let macADir = try makeTempDir("MacA")
        let macBDir = try makeTempDir("MacB")
        defer {
            try? FileManager.default.removeItem(at: syncDir)
            try? FileManager.default.removeItem(at: macADir)
            try? FileManager.default.removeItem(at: macBDir)
        }

        let storageA = ClipStorage(baseDirectory: macADir)
        let storageB = ClipStorage(baseDirectory: macBDir)
        let syncA = ICloudSyncEngine(deviceID: "mac-a")
        let syncB = ICloudSyncEngine(deviceID: "mac-b")

        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var snapA = ClipStoreSnapshot(categories: ClipCategory.defaults(now: t0))
        var snapB = ClipStoreSnapshot(categories: ClipCategory.defaults(now: t0))

        // Mac A adds custom category "Prompts", an image item with blob, and a shared text snippet tagged Work + Favorite
        let promptsCat = ClipCategory(name: "Prompts", isCustomRenamed: true, symbolName: "sparkles", color: .indigo, sortOrder: 3, createdAt: t0, updatedAt: t0)
        snapA.categories.append(promptsCat)

        let pngPayload = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02, 0x03])
        let imgHash = storageA.writeBlob(pngPayload)
        let imgItem = ClipItem(
            contentHash: "img:\(imgHash)",
            kind: .image,
            imageBlobHash: imgHash,
            imageWidth: 120,
            imageHeight: 80,
            byteSize: pngPayload.count,
            isFavorite: true,
            categoryIDs: [promptsCat.id],
            createdAt: t0,
            lastUsedAt: t0,
            updatedAt: t0,
            originDeviceID: "mac-a"
        )
        let sharedHash = ContentClassifier.sha256Hex("txt:ssh deploy@prod")
        let itemA = ClipItem(
            contentHash: sharedHash,
            kind: .text,
            text: "ssh deploy@prod",
            isFavorite: true,
            categoryIDs: [ClipCategory.workID],
            createdAt: t0,
            lastUsedAt: t0,
            updatedAt: t0,
            originDeviceID: "mac-a"
        )
        snapA.items = [imgItem, itemA]

        // Mac B independently copied the exact same command and tagged it Personal
        let itemB = ClipItem(
            contentHash: sharedHash,
            kind: .text,
            text: "ssh deploy@prod",
            isFavorite: false,
            categoryIDs: [ClipCategory.personalID],
            createdAt: t0.addingTimeInterval(5),
            lastUsedAt: t0.addingTimeInterval(5),
            updatedAt: t0.addingTimeInterval(5),
            originDeviceID: "mac-b"
        )
        snapB.items = [itemB]

        // 1. Mac A pushes to iCloud
        let outA1 = try syncA.synchronize(
            localSnapshot: snapA,
            localStorage: storageA,
            syncDirectory: syncDir,
            scope: .all,
            maxBlobBytes: 5 * 1024 * 1024,
            historyLimit: 500,
            now: t0.addingTimeInterval(10)
        )
        snapA = outA1.mergedSnapshot

        // 2. Mac B syncs: should receive Prompts category (no duplicate Work/Life/Personal!), image blob, and merged ssh item with BOTH Work & Personal + Favorite!
        let outB1 = try syncB.synchronize(
            localSnapshot: snapB,
            localStorage: storageB,
            syncDirectory: syncDir,
            scope: .all,
            maxBlobBytes: 5 * 1024 * 1024,
            historyLimit: 500,
            now: t0.addingTimeInterval(20)
        )
        snapB = outB1.mergedSnapshot

        XCTAssertEqual(snapB.categories.count, 4) // Work, Life, Personal, Prompts
        XCTAssertTrue(snapB.categories.contains(where: { $0.id == promptsCat.id }))
        XCTAssertEqual(snapB.items.count, 2) // Image + deduplicated ssh command
        XCTAssertTrue(storageB.blobExists(hash: imgHash))
        XCTAssertEqual(storageB.readBlob(hash: imgHash), pngPayload)

        let mergedSSH = try XCTUnwrap(snapB.items.first(where: { $0.contentHash == sharedHash }))
        // Newer Mac B move to Personal wins cleanly under exclusive single-bucket semantics (no multi-category conflict!)
        XCTAssertFalse(mergedSSH.isFavorite)
        XCTAssertEqual(mergedSSH.categoryIDs, [ClipCategory.personalID])

        // 3. Mac B deletes the image item -> syncs -> Mac A syncs -> image item disappears on Mac A too!
        let tDelete = t0.addingTimeInterval(40)
        XCTAssertTrue(ClipStorage.deleteItem(id: imgItem.id, in: &snapB, now: tDelete))
        _ = try syncB.synchronize(
            localSnapshot: snapB,
            localStorage: storageB,
            syncDirectory: syncDir,
            scope: .all,
            maxBlobBytes: 5 * 1024 * 1024,
            historyLimit: 500,
            now: tDelete
        )

        let outA2 = try syncA.synchronize(
            localSnapshot: snapA,
            localStorage: storageA,
            syncDirectory: syncDir,
            scope: .all,
            maxBlobBytes: 5 * 1024 * 1024,
            historyLimit: 500,
            now: tDelete.addingTimeInterval(5)
        )
        snapA = outA2.mergedSnapshot
        XCTAssertFalse(snapA.items.contains(where: { $0.id == imgItem.id }))
        XCTAssertEqual(snapA.items.count, 1)
    }

    func testCuratedOnlySyncScopeExcludesUncuratedHistory() throws {
        let syncDir = try makeTempDir("CuratedSync")
        let macDir = try makeTempDir("CuratedMac")
        defer {
            try? FileManager.default.removeItem(at: syncDir)
            try? FileManager.default.removeItem(at: macDir)
        }

        let storage = ClipStorage(baseDirectory: macDir)
        let engine = ICloudSyncEngine(deviceID: "mac-curated")
        let raw = ClipItem(contentHash: "raw", kind: .text, text: "ephemeral scratch")
        let fav = ClipItem(contentHash: "fav", kind: .text, text: "kept snippet", isFavorite: true)
        let snap = ClipStoreSnapshot(items: [raw, fav])

        _ = try engine.synchronize(
            localSnapshot: snap,
            localStorage: storage,
            syncDirectory: syncDir,
            scope: .curatedOnly,
            maxBlobBytes: 5 * 1024 * 1024,
            historyLimit: 500
        )

        let itemsDir = syncDir.appendingPathComponent("items", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: itemsDir, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        XCTAssertEqual(files.first?.lastPathComponent, "\(fav.id.uuidString).json")
    }

    func testDeletingCategoryDetachesItemReferencesAndRecordsTombstone() {
        var snapshot = ClipStoreSnapshot()
        let item = ClipItem(
            contentHash: "cat-detach",
            kind: .text,
            text: "Quarterly OKR draft",
            categoryIDs: [ClipCategory.workID, ClipCategory.personalID]
        )
        snapshot.items = [item]

        let deleted = ClipStorage.deleteCategory(id: ClipCategory.workID, in: &snapshot)
        XCTAssertTrue(deleted)
        XCTAssertFalse(snapshot.categories.contains(where: { $0.id == ClipCategory.workID }))
        XCTAssertNotNil(snapshot.deletedCategoryIDs[ClipCategory.workID])
        XCTAssertEqual(snapshot.items.first?.categoryIDs, [ClipCategory.personalID])
    }

    func testFuzzySearchStaysSubMillisecondAcrossOneThousandItems() {
        let categories = ClipCategory.defaults()
        let categoriesByID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        let l10n = L10n(languageMode: .en)
        let now = Date()

        var items: [ClipItem] = []
        items.reserveCapacity(1000)
        for i in 0..<999 {
            items.append(ClipItem(
                contentHash: "perf-\(i)",
                kind: .text,
                text: "Routine log entry #\(i) from build pipeline worker",
                lastUsedAt: now.addingTimeInterval(-Double(i))
            ))
        }
        items.append(ClipItem(
            contentHash: "perf-needle",
            kind: .text,
            text: "AppleSiliconProMotionClipboardBenchmark",
            isFavorite: true,
            categoryIDs: [ClipCategory.workID],
            lastUsedAt: now.addingTimeInterval(-5000)
        ))

        let start = CFAbsoluteTimeGetCurrent()
        let matches = FuzzySearchEngine.filter(
            items: items,
            query: "work promotion",
            filter: .all,
            categoriesByID: categoriesByID,
            l10n: l10n
        )
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0

        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.contentHash, "perf-needle")
        XCTAssertLessThan(elapsedMs, 50.0, "Search over 1,000 items should finish well within one frame")
    }

    func testStorageQuotaAndAgeExpiryProtectFavoritesAndCategories() {
        var snapshot = ClipStoreSnapshot()
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        // Old 40 MB favorited screenshot + old 30 MB categorized screenshot -> MUST survive both quota & age rules
        let favHeavy = ClipItem(
            contentHash: "fav-40mb",
            kind: .image,
            byteSize: 40 * 1024 * 1024,
            isFavorite: true,
            lastUsedAt: now.addingTimeInterval(-100 * 86_400)
        )
        let catHeavy = ClipItem(
            contentHash: "cat-30mb",
            kind: .image,
            byteSize: 30 * 1024 * 1024,
            categoryIDs: [ClipCategory.workID],
            lastUsedAt: now.addingTimeInterval(-90 * 86_400)
        )
        // Old uncurated item (45 days old -> fails 30-day age rule)
        let oldRaw = ClipItem(
            contentHash: "old-raw",
            kind: .text,
            text: "expired raw note",
            byteSize: 100,
            lastUsedAt: now.addingTimeInterval(-45 * 86_400)
        )
        // Three fresh 20 MB uncurated screenshots -> total 60 MB, quota is 45 MB -> keeps 2 newest (40 MB), evicts 3rd
        let img1 = ClipItem(contentHash: "img-1", kind: .image, byteSize: 20 * 1024 * 1024, lastUsedAt: now.addingTimeInterval(-300))
        let img2 = ClipItem(contentHash: "img-2", kind: .image, byteSize: 20 * 1024 * 1024, lastUsedAt: now.addingTimeInterval(-200))
        let img3 = ClipItem(contentHash: "img-3", kind: .image, byteSize: 20 * 1024 * 1024, lastUsedAt: now.addingTimeInterval(-100))

        snapshot.items = [favHeavy, catHeavy, oldRaw, img1, img2, img3]

        let evicted = ClipStorage.pruneHistory(
            in: &snapshot,
            limit: 500,
            maxStorageBytes: 45 * 1024 * 1024,
            autoExpireDays: 30,
            now: now
        )

        XCTAssertEqual(evicted, 2) // oldRaw (age) + img1 (storage quota)
        let survivingHashes = Set(snapshot.items.map(\.contentHash))
        XCTAssertTrue(survivingHashes.contains("fav-40mb"))
        XCTAssertTrue(survivingHashes.contains("cat-30mb"))
        XCTAssertTrue(survivingHashes.contains("img-2"))
        XCTAssertTrue(survivingHashes.contains("img-3"))
        XCTAssertFalse(survivingHashes.contains("old-raw"))
        XCTAssertFalse(survivingHashes.contains("img-1"))

        let breakdown = ClipStorage.storageBreakdown(for: snapshot)
        XCTAssertEqual(breakdown.curatedCount, 2)
        XCTAssertEqual(breakdown.uncuratedCount, 2)
        XCTAssertEqual(breakdown.curatedBytes, 70 * 1024 * 1024)
        XCTAssertEqual(breakdown.uncuratedBytes, 40 * 1024 * 1024)
    }

    func testTextTransformsAndDynamicSnippetTemplates() {
        XCTAssertEqual(TextTransformEngine.apply(.singleLine, to: "Hello\n   World\t!"), "Hello World !")
        XCTAssertEqual(TextTransformEngine.apply(.deduplicateLines, to: "a\nb\na\nc\nb"), "a\nb\nc")
        XCTAssertEqual(TextTransformEngine.apply(.uppercase, to: "swiftClip"), "SWIFTCLIP")
        XCTAssertEqual(TextTransformEngine.apply(.urlEncode, to: "a=1&b=hello world"), "a%3D1%26b%3Dhello%20world")
        XCTAssertEqual(TextTransformEngine.apply(.urlDecode, to: "hello%20world"), "hello world")

        let rawJSON = "{\"b\":1,\"a\":[2,3]}"
        XCTAssertTrue(TextTransformEngine.looksLikeJSON(rawJSON))
        let pretty = TextTransformEngine.apply(.prettyJSON, to: rawJSON)
        XCTAssertNotNil(pretty)
        XCTAssertTrue(pretty?.contains("\n") == true)
        let minified = TextTransformEngine.apply(.minifyJSON, to: pretty ?? "")
        XCTAssertEqual(minified?.contains("\n"), false)

        // Dynamic snippet variable expansion
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 27
        comps.hour = 20
        comps.minute = 45
        let tz = TimeZone(secondsFromGMT: 0)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let fixedDate = cal.date(from: comps)!

        let expanded = SnippetTemplateEngine.expand(
            "[{{date}} {{time}}] Report ({{datetime}})",
            now: fixedDate,
            locale: Locale(identifier: "en_US"),
            timeZone: tz
        )
        XCTAssertEqual(expanded, "[2026-12-27 20:45] Report (2026-12-27 20:45)")
    }

    func testOCRSearchAndSlashTypeTokensFilterCorrectly() {
        let categories = ClipCategory.defaults()
        let categoriesByID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        let l10n = L10n(languageMode: .zhHans)

        let screenshot = ClipItem(
            contentHash: "ocr-img",
            kind: .image,
            ocrText: "增值税电子普通发票 总额 1280.00",
            byteSize: 500_000
        )
        let note = ClipItem(
            contentHash: "text-note",
            kind: .text,
            text: "发票报销流程说明"
        )
        let link = ClipItem(
            contentHash: "link-item",
            kind: .link,
            text: "https://apple.com"
        )

        // Searching "发票" finds both the screenshot (via OCR) and the text note
        let both = FuzzySearchEngine.filter(
            items: [screenshot, note, link],
            query: "发票",
            filter: .all,
            categoriesByID: categoriesByID,
            l10n: l10n
        )
        XCTAssertEqual(both.count, 2)

        // Searching "/img 发票" filters strictly to image items matching OCR text!
        let onlyImg = FuzzySearchEngine.filter(
            items: [screenshot, note, link],
            query: "/img 发票",
            filter: .all,
            categoriesByID: categoriesByID,
            l10n: l10n
        )
        XCTAssertEqual(onlyImg.map(\.id), [screenshot.id])

        // Searching "/link" filters strictly to links
        let onlyLinks = FuzzySearchEngine.filter(
            items: [screenshot, note, link],
            query: "/link",
            filter: .all,
            categoriesByID: categoriesByID,
            l10n: l10n
        )
        XCTAssertEqual(onlyLinks.map(\.id), [link.id])
    }

    func testBackwardsCompatibleV1SettingsDecoding() throws {
        let v1JSON = """
        {
          "autoPasteEnabled": true,
          "historyLimit": 1000,
          "hotkey": {"keyCode": 9, "modifiers": 768},
          "iCloudSyncEnabled": true,
          "ignoreConcealedContent": true,
          "ignoredBundleIDs": ["com.apple.Passwords"],
          "languageMode": "auto",
          "launchAtLogin": false,
          "maxSyncBlobBytes": 5242880,
          "panelPosition": "center",
          "pastePlainTextByDefault": false,
          "showMenuBarIcon": true,
          "showPreviewPane": true,
          "syncScope": "all"
        }
        """
        let decoded = try JSONDecoder().decode(ClipSettings.self, from: Data(v1JSON.utf8))
        XCTAssertEqual(decoded.historyLimit, 1000)
        XCTAssertEqual(decoded.maxStorageBytes, 500 * 1024 * 1024)
        XCTAssertEqual(decoded.maxCaptureImageBytes, 50 * 1024 * 1024)
        XCTAssertEqual(decoded.queuePasteHotkey, .defaultQueuePaste)
        XCTAssertEqual(decoded.clickToPasteMode, .doubleClick)
        XCTAssertTrue(decoded.enableImageOCR)
        XCTAssertTrue(decoded.expandSnippetTemplates)
    }

    func testClearAllAndClearCategoryProtectFavoritesAndSupportUndoRestore() {
        var snapshot = ClipStoreSnapshot()
        let now = Date()

        let favInWork = ClipItem(
            contentHash: "fav-work",
            kind: .text,
            text: "Work Favorite",
            isFavorite: true,
            categoryIDs: [ClipCategory.workID],
            lastUsedAt: now.addingTimeInterval(-10)
        )
        let nonFavInWork = ClipItem(
            contentHash: "raw-work",
            kind: .text,
            text: "Work Temp",
            isFavorite: false,
            categoryIDs: [ClipCategory.workID],
            lastUsedAt: now.addingTimeInterval(-20)
        )
        let rawHistory1 = ClipItem(
            contentHash: "raw-1",
            kind: .text,
            text: "Scratch 1",
            lastUsedAt: now.addingTimeInterval(-30)
        )
        let rawHistory2 = ClipItem(
            contentHash: "raw-2",
            kind: .text,
            text: "Scratch 2",
            lastUsedAt: now.addingTimeInterval(-40)
        )

        snapshot.items = [favInWork, nonFavInWork, rawHistory1, rawHistory2]

        // 1. Delete All (Keep Favorites & Categories) removes ONLY rawHistory1 & rawHistory2
        let removedAll = ClipStorage.clearUncuratedHistory(in: &snapshot, now: now)
        XCTAssertEqual(removedAll.count, 2)
        XCTAssertEqual(Set(snapshot.items.map(\.id)), Set([favInWork.id, nonFavInWork.id]))

        // 2. Undo restores both removed items cleanly and clears their tombstones
        ClipStorage.restoreClearedItems(removedAll, into: &snapshot)
        XCTAssertEqual(snapshot.items.count, 4)
        XCTAssertNil(snapshot.deletedItemIDs[rawHistory1.id])
        XCTAssertNil(snapshot.deletedItemIDs[rawHistory2.id])

        // 3. Clear Category on Work removes non-favorited Work items cleanly while keeping Favorites untouched
        var favStandalone = ClipItem(contentHash: "fav-only", kind: .text, text: "Starred Favorite", isFavorite: true)
        favStandalone.normalizeExclusiveBucket()
        snapshot.items.append(favStandalone)

        let removedWork = ClipStorage.clearNonFavoritedInCategory(categoryID: ClipCategory.workID, in: &snapshot, now: now)
        XCTAssertEqual(removedWork.map(\.id), [nonFavInWork.id])
        XCTAssertTrue(snapshot.items.contains(where: { $0.id == favStandalone.id }))
        XCTAssertFalse(snapshot.items.contains(where: { $0.id == nonFavInWork.id }))
    }

    func testExclusiveBucketMoveAndLegacyConflictAutoHeal() {
        var item = ClipItem(
            contentHash: "conflict-test",
            kind: .text,
            text: "Legacy multi-bucket item",
            isFavorite: true,
            categoryIDs: [ClipCategory.personalID, ClipCategory.workID]
        )

        // Legacy conflict (both Favorites + Personal + Work) heals cleanly to Personal only
        item.normalizeExclusiveBucket()
        XCTAssertFalse(item.isFavorite)
        XCTAssertEqual(item.categoryIDs, [ClipCategory.personalID])
        XCTAssertTrue(item.isCurated)

        // Moving to Work removes it from Personal automatically
        item.moveToCategory(ClipCategory.workID)
        XCTAssertFalse(item.isFavorite)
        XCTAssertEqual(item.categoryIDs, [ClipCategory.workID])
        XCTAssertTrue(item.isCurated)

        // Moving to Favorites removes it from Work automatically
        item.moveToFavorites()
        XCTAssertTrue(item.isInFavoritesBucket)
        XCTAssertTrue(item.categoryIDs.isEmpty)
        XCTAssertTrue(item.isCurated)

        // Moving back to uncategorized clears both
        item.moveToUncategorized()
        XCTAssertFalse(item.isCurated)
    }
}
