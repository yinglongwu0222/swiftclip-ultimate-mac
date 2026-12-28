import Foundation

public enum FuzzySearchEngine {
    public struct RankedResult: Sendable {
        public let item: ClipItem
        public let score: Int
    }

    public static func filter(
        items: [ClipItem],
        query: String,
        filter: CategoryFilter,
        kindFilter: ClipKind? = nil,
        categoriesByID: [UUID: ClipCategory],
        l10n: L10n
    ) -> [ClipItem] {
        // Support instant slash type tokens inside query: /img /link /color /file /text
        let rawTrimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var effectiveKindFilter = kindFilter
        var remainingTokens: [String] = []
        for rawToken in rawTrimmed.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init) {
            switch rawToken {
            case "/img", "/image", "/pic", "/图", "/图片":
                effectiveKindFilter = .image
            case "/link", "/url", "/链接":
                effectiveKindFilter = .link
            case "/color", "/hex", "/颜色":
                effectiveKindFilter = .color
            case "/file", "/files", "/文件":
                effectiveKindFilter = .file
            case "/text", "/文本":
                effectiveKindFilter = .text
            default:
                remainingTokens.append(rawToken)
            }
        }

        let categoryFiltered = items.filter { item in
            if let kf = effectiveKindFilter {
                if kf == .text {
                    guard item.kind == .text || item.kind == .richText else { return false }
                } else if item.kind != kf {
                    return false
                }
            }
            switch filter {
            case .all:
                return true
            case .favorites:
                return item.isInFavoritesBucket
            case .category(let categoryID):
                return item.primaryCategoryID == categoryID
            }
        }

        guard !remainingTokens.isEmpty else {
            return categoryFiltered.sorted { lhs, rhs in
                if lhs.lastUsedAt != rhs.lastUsedAt {
                    return lhs.lastUsedAt > rhs.lastUsedAt
                }
                return lhs.createdAt > rhs.createdAt
            }
        }

        let tokens = remainingTokens

        var ranked: [RankedResult] = []
        ranked.reserveCapacity(min(categoryFiltered.count, 128))

        for item in categoryFiltered {
            if let score = matchScore(
                item: item,
                tokens: tokens,
                categoriesByID: categoriesByID,
                l10n: l10n
            ) {
                ranked.append(RankedResult(item: item, score: score))
            }
        }

        ranked.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            if lhs.item.lastUsedAt != rhs.item.lastUsedAt {
                return lhs.item.lastUsedAt > rhs.item.lastUsedAt
            }
            return lhs.item.useCount > rhs.item.useCount
        }

        return ranked.map(\.item)
    }

    private static func matchScore(
        item: ClipItem,
        tokens: [String],
        categoriesByID: [UUID: ClipCategory],
        l10n: L10n
    ) -> Int? {
        let titleLower = (item.title ?? "").lowercased()
        let textLower = (item.text ?? "").lowercased()
        let ocrLower = (item.ocrText ?? "").lowercased()
        let filesLower = item.filePaths.map { URL(fileURLWithPath: $0).lastPathComponent.lowercased() }.joined(separator: " ")
        let appLower = (item.sourceAppName ?? "").lowercased()
        let colorLower = (item.colorHex ?? "").lowercased()
        let categoryNamesLower = item.categoryIDs
            .compactMap { categoriesByID[$0]?.localizedName(using: l10n).lowercased() }
            .joined(separator: " ")
        let kindLower = kindSearchTag(for: item.kind)

        let primaryFields = [titleLower, textLower, ocrLower, filesLower, colorLower]
        let secondaryFields = [categoryNamesLower, appLower, kindLower]

        var totalScore = 0

        for token in tokens {
            var bestTokenScore: Int?

            for (index, field) in primaryFields.enumerated() where !field.isEmpty {
                if let fieldScore = scoreField(field: field, token: token) {
                    let boost = index == 0 ? 40 : 20
                    let candidate = fieldScore + boost
                    if bestTokenScore == nil || candidate > bestTokenScore! {
                        bestTokenScore = candidate
                    }
                }
            }

            if bestTokenScore == nil {
                for field in secondaryFields where !field.isEmpty {
                    if let fieldScore = scoreField(field: field, token: token) {
                        if bestTokenScore == nil || fieldScore > bestTokenScore! {
                            bestTokenScore = fieldScore
                        }
                    }
                }
            }

            guard let matched = bestTokenScore else {
                return nil
            }
            totalScore += matched
        }

        if item.isFavorite {
            totalScore += 12
        }
        totalScore += min(item.useCount, 20)
        return totalScore
    }

    private static func scoreField(field: String, token: String) -> Int? {
        if field == token {
            return 220
        }
        if field.hasPrefix(token) {
            return 170
        }
        if let range = field.range(of: token) {
            let offset = field.distance(from: field.startIndex, to: range.lowerBound)
            let boundaryBonus: Int
            if offset == 0 {
                boundaryBonus = 30
            } else {
                let prevIndex = field.index(before: range.lowerBound)
                let prev = field[prevIndex]
                boundaryBonus = (prev.isWhitespace || prev == "/" || prev == "." || prev == "_" || prev == "-") ? 25 : 0
            }
            let proximity = max(0, 40 - min(offset, 40))
            return 100 + boundaryBonus + proximity
        }

        // Subsequence fuzzy match (skip ultra-long text for O(n) speed)
        guard token.count >= 2, token.count <= 32, field.count <= 600 else {
            return nil
        }

        var tokenIdx = token.startIndex
        var consecutive = 0
        var maxConsecutive = 0
        var lastMatched = false
        var firstMatchPos: Int?
        var pos = 0

        for ch in field {
            if ch == token[tokenIdx] {
                if firstMatchPos == nil { firstMatchPos = pos }
                consecutive = lastMatched ? consecutive + 1 : 1
                if consecutive > maxConsecutive { maxConsecutive = consecutive }
                lastMatched = true
                token.formIndex(after: &tokenIdx)
                if tokenIdx == token.endIndex {
                    let startPenalty = min(firstMatchPos ?? 0, 30)
                    return 45 + (maxConsecutive * 8) - startPenalty
                }
            } else {
                lastMatched = false
            }
            pos += 1
        }
        return nil
    }

    private static func kindSearchTag(for kind: ClipKind) -> String {
        switch kind {
        case .text: return "text 文本"
        case .richText: return "rich text 富文本"
        case .link: return "link url 链接 网址"
        case .color: return "color hex 颜色"
        case .image: return "image screenshot photo 图片 截图"
        case .file: return "file folder 文件"
        }
    }
}
