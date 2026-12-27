import Foundation

public enum TextTransformAction: String, CaseIterable, Identifiable, Sendable {
    case singleLine
    case trimWhitespace
    case uppercase
    case lowercase
    case titleCase
    case prettyJSON
    case minifyJSON
    case deduplicateLines
    case urlDecode
    case urlEncode

    public var id: String { rawValue }
}

public enum TextTransformEngine {
    public static func apply(_ action: TextTransformAction, to text: String) -> String? {
        switch action {
        case .singleLine:
            return ContentClassifier.condensedPreview(text, maxLength: Int.max)

        case .trimWhitespace:
            return text
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)

        case .uppercase:
            return text.uppercased()

        case .lowercase:
            return text.lowercased()

        case .titleCase:
            return text.localizedCapitalized

        case .prettyJSON:
            guard let data = text.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  JSONSerialization.isValidJSONObject(object),
                  let formatted = try? JSONSerialization.data(
                    withJSONObject: object,
                    options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                  ),
                  let output = String(data: formatted, encoding: .utf8) else {
                return nil
            }
            return output

        case .minifyJSON:
            guard let data = text.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  JSONSerialization.isValidJSONObject(object),
                  let compact = try? JSONSerialization.data(
                    withJSONObject: object,
                    options: [.withoutEscapingSlashes]
                  ),
                  let output = String(data: compact, encoding: .utf8) else {
                return nil
            }
            return output

        case .deduplicateLines:
            var seen: Set<String> = []
            var unique: [String] = []
            for line in text.components(separatedBy: .newlines) {
                if seen.insert(line).inserted {
                    unique.append(line)
                }
            }
            return unique.joined(separator: "\n")

        case .urlDecode:
            return text.removingPercentEncoding

        case .urlEncode:
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "&=?+")
            return text.addingPercentEncoding(withAllowedCharacters: allowed)
        }
    }

    public static func looksLikeJSON(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (trimmed.hasPrefix("{") && trimmed.hasSuffix("}"))
            || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) else {
            return false
        }
        guard let data = trimmed.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }
}

public enum SnippetTemplateEngine {
    public static let supportedTokens: [String] = [
        "{{date}}",
        "{{time}}",
        "{{datetime}}",
        "{{weekday}}",
        "{{uuid}}"
    ]

    public static func containsTemplateTokens(_ text: String) -> Bool {
        for token in supportedTokens {
            if text.contains(token) { return true }
        }
        return false
    }

    public static func expand(
        _ text: String,
        now: Date = Date(),
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        guard containsTemplateTokens(text) else { return text }

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        dateFmt.timeZone = timeZone
        dateFmt.dateFormat = "yyyy-MM-dd"

        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: "en_US_POSIX")
        timeFmt.timeZone = timeZone
        timeFmt.dateFormat = "HH:mm"

        let dateTimeFmt = DateFormatter()
        dateTimeFmt.locale = Locale(identifier: "en_US_POSIX")
        dateTimeFmt.timeZone = timeZone
        dateTimeFmt.dateFormat = "yyyy-MM-dd HH:mm"

        let weekdayFmt = DateFormatter()
        weekdayFmt.locale = locale
        weekdayFmt.timeZone = timeZone
        weekdayFmt.dateFormat = "EEEE"

        var out = text
        if out.contains("{{date}}") {
            out = out.replacingOccurrences(of: "{{date}}", with: dateFmt.string(from: now))
        }
        if out.contains("{{time}}") {
            out = out.replacingOccurrences(of: "{{time}}", with: timeFmt.string(from: now))
        }
        if out.contains("{{datetime}}") {
            out = out.replacingOccurrences(of: "{{datetime}}", with: dateTimeFmt.string(from: now))
        }
        if out.contains("{{weekday}}") {
            out = out.replacingOccurrences(of: "{{weekday}}", with: weekdayFmt.string(from: now))
        }
        if out.contains("{{uuid}}") {
            out = out.replacingOccurrences(of: "{{uuid}}", with: UUID().uuidString)
        }
        return out
    }
}
