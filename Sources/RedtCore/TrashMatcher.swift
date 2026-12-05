// Copyright (c) 2026 LanDen Labs - Dennis Lang
import Foundation

/// Decides whether a file is "trash" (may be deleted so its folder counts as empty).
/// One instance is shared by the scanner and the deleter so both apply identical rules.
/// Immutable after construction, so it is safe to use from many threads.
///
/// Pattern lines (one per line, case-insensitive):
///   name.ext   exact file name
///   *.tmp      wildcard (* = any characters)
///   /regex/    regular expression. If invalid (e.g. "/*.tmp$/") the body is used
///              as a wildcard instead, with any ^ and $ anchors removed.
public final class TrashMatcher: @unchecked Sendable {
    private let names: Set<String>
    private let regexes: [NSRegularExpression]
    private let zeroLengthIsTrash: Bool

    /// Descriptions of patterns that needed the wildcard fallback (for logging).
    public let warnings: [String]

    public init(patternLines: String, zeroLengthIsTrash: Bool) {
        self.zeroLengthIsTrash = zeroLengthIsTrash
        var names = Set<String>()
        var regexes = [NSRegularExpression]()
        var warnings = [String]()

        for pattern in TrashMatcher.splitLines(patternLines) {
            if pattern.count > 2, pattern.hasPrefix("/"), pattern.hasSuffix("/") {
                let body = String(pattern.dropFirst().dropLast())
                do {
                    regexes.append(try NSRegularExpression(pattern: body, options: [.caseInsensitive]))
                } catch {
                    let wildcard = TrashMatcher.trimAnchors(body)
                    warnings.append("Invalid regex \(pattern), using wildcard \(wildcard)")
                    if let re = TrashMatcher.wildcardRegex(wildcard) { regexes.append(re) }
                }
            } else if pattern.contains("*") {
                if let re = TrashMatcher.wildcardRegex(pattern) { regexes.append(re) }
            } else {
                names.insert(TrashMatcher.normalize(pattern))
            }
        }
        self.names = names
        self.regexes = regexes
        self.warnings = warnings
    }

    public func isTrash(name: String, size: Int) -> Bool {
        if zeroLengthIsTrash && size == 0 { return true }
        let key = TrashMatcher.normalize(name)
        if names.contains(key) { return true }
        let range = NSRange(key.startIndex..., in: key)
        return regexes.contains { $0.firstMatch(in: key, options: [], range: range) != nil }
    }

    /// Split multi-line text into trimmed, non-blank lines.
    public static func splitLines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    // File names on disk may be decomposed (NFD); typed patterns are usually composed.
    private static func normalize(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping.lowercased()
    }

    private static func trimAnchors(_ s: String) -> String {
        var body = Substring(s)
        while body.hasPrefix("^") { body = body.dropFirst() }
        while body.hasSuffix("$") { body = body.dropLast() }
        return String(body)
    }

    private static func wildcardRegex(_ pattern: String) -> NSRegularExpression? {
        let escaped = NSRegularExpression.escapedPattern(for: normalize(pattern))
            .replacingOccurrences(of: "\\*", with: ".*")
        return try? NSRegularExpression(pattern: "^" + escaped + "$", options: [.caseInsensitive])
    }
}
