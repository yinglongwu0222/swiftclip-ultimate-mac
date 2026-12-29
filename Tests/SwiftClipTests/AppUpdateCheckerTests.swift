import Foundation
import XCTest
@testable import SwiftClipCore

final class AppUpdateCheckerTests: XCTestCase {
    func testParseReleaseAcceptsCanonicalTagAndRejectsUntrustedURLs() throws {
        let valid = try XCTUnwrap(URL(string: "https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/tag/v1.3.0"))
        let release = try XCTUnwrap(AppUpdateChecker.parseRelease(from: valid))
        XCTAssertEqual(release.version, "1.3.0")
        XCTAssertEqual(release.releaseURL, valid)

        let invalid = [
            "http://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/tag/v1.3.0",
            "https://evil.com/yinglongwu0222/swiftclip-ultimate-mac/releases/tag/v1.3.0",
            "https://github.com/other/repo/releases/tag/v1.3.0",
            "https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/latest",
            "https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/tag/v1.3.0-rc1"
        ]
        for raw in invalid {
            XCTAssertNil(AppUpdateChecker.parseRelease(from: try XCTUnwrap(URL(string: raw))))
        }
    }

    func testSemanticVersionCompare() {
        XCTAssertTrue(AppUpdateChecker.isNewer(latest: "1.3.0", current: "1.2.2"))
        XCTAssertTrue(AppUpdateChecker.isNewer(latest: "1.10.0", current: "1.3.0"))
        XCTAssertTrue(AppUpdateChecker.isNewer(latest: "2.0.0", current: "1.9.9"))
        XCTAssertFalse(AppUpdateChecker.isNewer(latest: "1.3.0", current: "1.3.0"))
        XCTAssertFalse(AppUpdateChecker.isNewer(latest: "1.3", current: "1.3.0"))
        XCTAssertFalse(AppUpdateChecker.isNewer(latest: "1.2.2", current: "1.3.0"))
    }

    func testExtractReleaseHandlesRedirectAndDirectResponse() throws {
        let tagURL = try XCTUnwrap(URL(string: "https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/tag/v1.4.0"))
        let redirect = try XCTUnwrap(HTTPURLResponse(
            url: AppUpdateChecker.latestReleaseURL,
            statusCode: 302,
            httpVersion: "HTTP/2",
            headerFields: ["Location": tagURL.absoluteString]
        ))
        XCTAssertEqual(AppUpdateChecker.extractRelease(from: redirect)?.version, "1.4.0")

        let direct = try XCTUnwrap(HTTPURLResponse(
            url: tagURL,
            statusCode: 200,
            httpVersion: "HTTP/2",
            headerFields: nil
        ))
        XCTAssertEqual(AppUpdateChecker.extractRelease(from: direct)?.version, "1.4.0")

        let trailingSlash = try XCTUnwrap(URL(string: "https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/tag/v1.4.1/"))
        XCTAssertEqual(AppUpdateChecker.parseRelease(from: trailingSlash)?.version, "1.4.1")
    }

    func testMacOS27PermissionCopyUsesProtectionOverrideNaming() {
        let zh27 = L10n(languageMode: .zhHans, isMacOS27OrLater: true)
        XCTAssertTrue(zh27.accessibilityMissing.contains("系统与App保护覆盖"))
        XCTAssertTrue(zh27.accessibilityReauthHint.contains("控制整台Mac和所有App"))

        let en27 = L10n(languageMode: .en, isMacOS27OrLater: true)
        XCTAssertTrue(en27.accessibilityMissing.contains("System & App Protection Override"))

        let zhLegacy = L10n(languageMode: .zhHans, isMacOS27OrLater: false)
        XCTAssertTrue(zhLegacy.accessibilityMissing.contains("辅助功能"))
    }
}
