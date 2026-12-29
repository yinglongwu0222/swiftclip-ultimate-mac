import Foundation

public struct AppRelease: Equatable, Sendable {
    public let version: String
    public let releaseURL: URL

    public init(version: String, releaseURL: URL) {
        self.version = version
        self.releaseURL = releaseURL
    }
}

public enum AppUpdateStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(latestVersion: String)
    case updateAvailable(AppRelease)
    case failed(String)
}

/// Zero-dependency GitHub Release checker using a single HTTP `HEAD` redirect request
/// against `/releases/latest` (no GitHub API rate limit, zero response body, opt-in only).
public final class AppUpdateChecker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    public static let releasesPageURL = URL(string: "https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases")!
    public static let latestReleaseURL = URL(string: "https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/latest")!

    private static let expectedHost = "github.com"
    private static let expectedTagPrefix = "/yinglongwu0222/swiftclip-ultimate-mac/releases/tag/"

    public override init() {
        super.init()
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "SwiftClip.AppUpdateChecker", code: 4001, userInfo: [NSLocalizedDescriptionKey: message])
    }

    public func checkLatestRelease() async throws -> AppRelease {
        let head = try await performReleaseRequest(method: "HEAD")
        if let release = Self.extractRelease(from: head) {
            return release
        }
        // Some corporate proxies reject HTTP HEAD with 405/403; retry once with non-redirected GET (0 body on 302).
        if head.statusCode == 405 || head.statusCode == 403 {
            let get = try await performReleaseRequest(method: "GET")
            if let release = Self.extractRelease(from: get) {
                return release
            }
            throw Self.failure("No valid release tag found (HTTP \(get.statusCode))")
        }
        throw Self.failure("No valid release tag found (HTTP \(head.statusCode))")
    }

    private func performReleaseRequest(method: String) async throws -> HTTPURLResponse {
        var request = URLRequest(url: Self.latestReleaseURL)
        request.httpMethod = method
        request.setValue("SwiftClip", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 12
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw Self.failure("Invalid response from GitHub")
        }
        return http
    }

    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    public static func extractRelease(from response: HTTPURLResponse) -> AppRelease? {
        let candidate: URL?
        if (300...399).contains(response.statusCode),
           let location = response.value(forHTTPHeaderField: "Location") {
            candidate = URL(string: location, relativeTo: response.url)?.absoluteURL
        } else if response.statusCode == 200 {
            candidate = response.url
        } else {
            candidate = nil
        }
        guard let candidate else { return nil }
        return parseRelease(from: candidate)
    }

    public static func parseRelease(from url: URL) -> AppRelease? {
        guard url.scheme?.lowercased() == "https",
              url.host?.lowercased() == expectedHost,
              url.path.hasPrefix(expectedTagPrefix) else {
            return nil
        }
        let rawTag = String(url.path.dropFirst(expectedTagPrefix.count))
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !rawTag.isEmpty, !rawTag.contains("/") else { return nil }
        let normalized = rawTag.hasPrefix("v") || rawTag.hasPrefix("V")
            ? String(rawTag.dropFirst())
            : rawTag
        guard parseVersionComponents(normalized) != nil else { return nil }
        guard let canonicalURL = URL(string: "https://\(expectedHost)\(expectedTagPrefix)\(rawTag)") else {
            return nil
        }
        return AppRelease(version: normalized, releaseURL: canonicalURL)
    }

    public static func parseVersionComponents(_ version: String) -> [Int]? {
        let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...4).contains(parts.count) else { return nil }
        var nums: [Int] = []
        nums.reserveCapacity(parts.count)
        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isASCII), part.allSatisfy(\.isNumber),
                  let val = Int(part) else {
                return nil
            }
            nums.append(val)
        }
        return nums
    }

    public static func isNewer(latest: String, current: String) -> Bool {
        guard let latestParts = parseVersionComponents(latest),
              let currentParts = parseVersionComponents(current) else {
            return false
        }
        let count = max(latestParts.count, currentParts.count)
        for i in 0..<count {
            let l = i < latestParts.count ? latestParts[i] : 0
            let c = i < currentParts.count ? currentParts[i] : 0
            if l != c { return l > c }
        }
        return false
    }
}
