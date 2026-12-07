import Foundation

/// The colon retry of the frontmatter decode.
///
/// This is the rule of the `FoundationModelsSkills` frontmatter decoder. An
/// author often writes a text value that holds an unquoted `: `, for example
/// `description: Deploy to staging: run the tests`. A strict YAML parser
/// reads it as a nested mapping and fails. The retry puts the value in double
/// quotes.
///
/// Each file format names the keys that the retry can change: the agent file
/// names `description`, and the schedule file names its free-text keys. The
/// retry changes only the first top-level line of each named key. A value
/// that continues on more lines keeps its other lines, thus the retried text
/// does not parse, and the decode fails.
enum FrontmatterColonRetry {
    /// The text that the retry changes, and the keys that it put in quotes.
    struct Retry: Sendable, Equatable {
        /// The frontmatter text with the values in quotes.
        let text: String

        /// The keys whose value the retry put in quotes, in the order of the
        /// keys that the caller named.
        let quotedKeys: [String]
    }

    /// The character after a key at the start of a line.
    private static let keySeparator = ":"

    /// The line end character of a text with Windows line ends.
    private static let carriageReturn = "\r"

    /// Gives the note that a decode records when the retry made it succeed.
    ///
    /// - Parameter keys: The keys whose value the retry put in quotes.
    /// - Returns: The note, for example "the frontmatter YAML did not decode
    ///   until the unquoted 'description:' value was put in quotes".
    static func note(quoting keys: [String]) -> String {
        let names = keys.map { "'\($0)\(keySeparator)'" }.joined(separator: " and ")
        let verb = keys.count == 1 ? "value was" : "values were"
        return "the frontmatter YAML did not decode until the unquoted \(names) \(verb) put in quotes"
    }

    /// Puts the value of each named key of `yaml` in double quotes.
    ///
    /// - Parameters:
    ///   - keys: The keys whose value the retry can change.
    ///   - yaml: The frontmatter text that did not parse.
    /// - Returns: The text with the values in quotes, with each `\` and `"`
    ///   of a value escaped. `nil` when no named key has a top-level line
    ///   with a value that is not empty and not in quotes: a retry of the
    ///   same text cannot succeed.
    static func quoting(keys: [String], in yaml: String) -> Retry? {
        var lines = yaml.components(separatedBy: "\n")
        let quotedKeys = keys.filter { key in quote(key, in: &lines) }
        guard !quotedKeys.isEmpty else {
            return nil
        }
        return Retry(text: lines.joined(separator: "\n"), quotedKeys: quotedKeys)
    }

    /// Puts the value of the first top-level line of `key` in double quotes.
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - lines: The lines of the frontmatter. The call changes the line of
    ///     the key.
    /// - Returns: `true` when the call changed the line.
    private static func quote(_ key: String, in lines: inout [String]) -> Bool {
        let linePrefix = key + keySeparator
        guard let index = lines.firstIndex(where: { $0.hasPrefix(linePrefix) }) else {
            return false
        }
        let line = lines[index]
        let hasCarriageReturn = line.hasSuffix(carriageReturn)
        let content = hasCarriageReturn ? String(line.dropLast()) : line
        let value = content.dropFirst(linePrefix.count).trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty, !isQuoted(value) else {
            return false
        }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        lines[index] = "\(linePrefix) \"\(escaped)\"" + (hasCarriageReturn ? carriageReturn : "")
        return true
    }

    /// Reports whether `value` starts and ends with the same quote mark.
    ///
    /// - Parameter value: The trimmed value of a key line.
    /// - Returns: `true` when the value is in single or double quotes.
    private static func isQuoted(_ value: String) -> Bool {
        ["\"", "'"].contains { quote in
            value.count > 1 && value.hasPrefix(quote) && value.hasSuffix(quote)
        }
    }
}
