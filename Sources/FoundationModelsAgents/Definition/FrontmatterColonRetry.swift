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
    /// One line whose value the retry put in quotes.
    struct QuotedLine: Sendable, Equatable {
        /// The key of the line.
        let key: String

        /// The line as the file writes it, with no line end.
        let written: String

        /// The line with its value in double quotes, with no line end.
        let quoted: String
    }

    /// The text that the retry changes, and the lines that it put in quotes.
    struct Retry: Sendable, Equatable {
        /// The frontmatter text with the values in quotes.
        let text: String

        /// The lines whose value the retry put in quotes, in the order of
        /// the keys that the caller named.
        let lines: [QuotedLine]

        /// The keys whose value the retry put in quotes, in the order of the
        /// keys that the caller named.
        var quotedKeys: [String] {
            lines.map(\.key)
        }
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

    /// Parses `yaml` with `parse`, and parses it one more time with the
    /// colon retry when the first parse gives no value.
    ///
    /// The decode of an agent file and the decode of a schedule file
    /// (`FrontmatterValueReader.decodedMapping`) use this one retry. An edit
    /// does not use it: a frontmatter that reads only after the retry stops
    /// the edit (`FrontmatterEditRefusal`).
    ///
    /// - Parameters:
    ///   - yaml: The text between the `---` fences.
    ///   - keys: The keys whose value the retry can put in quotes.
    ///   - parse: The parse. A parse that throws or gives `nil` failed.
    /// - Returns: The value and the decode notes: one note when the retry
    ///   made the parse succeed. `nil` when the text does not parse after
    ///   the retry.
    static func parse<Value>(
        _ yaml: String, retryingKeys keys: [String], with parse: (String) throws -> Value?
    ) -> (value: Value, notes: [String])? {
        if let value = try? parse(yaml) {
            return (value, [])
        }
        guard let retry = quoting(keys: keys, in: yaml), let value = try? parse(retry.text) else {
            return nil
        }
        return (value, [note(quoting: retry.quotedKeys)])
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
        let lines = yaml.components(separatedBy: "\n")
        let quotedLines = keys.compactMap { key in quotedLine(of: key, in: lines) }
        guard !quotedLines.isEmpty else {
            return nil
        }
        let newLineByIndex = Dictionary(quotedLines.map { ($0.index, $0.newLine) }) { first, _ in first }
        let rewritten = lines.indices.map { index in newLineByIndex[index] ?? lines[index] }
        return Retry(text: rewritten.joined(separator: "\n"), lines: quotedLines.map(\.line))
    }

    /// Gives the first top-level line of `key` with its value in double
    /// quotes. The call changes no line.
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - lines: The lines of the frontmatter.
    /// - Returns: The index of the line, the new line with the line end of
    ///   the old line, and the two forms of the line. `nil` when the key has
    ///   no top-level line, or its value is empty or already in quotes.
    private static func quotedLine(
        of key: String, in lines: [String]
    ) -> (index: Int, newLine: String, line: QuotedLine)? {
        let linePrefix = key + keySeparator
        guard let index = lines.firstIndex(where: { $0.hasPrefix(linePrefix) }) else {
            return nil
        }
        let line = lines[index]
        let hasCarriageReturn = line.hasSuffix(carriageReturn)
        let content = hasCarriageReturn ? String(line.dropLast()) : line
        let value = content.dropFirst(linePrefix.count).trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty, !isQuoted(value) else {
            return nil
        }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let quoted = "\(linePrefix) \"\(escaped)\""
        let newLine = quoted + (hasCarriageReturn ? carriageReturn : "")
        return (index, newLine, QuotedLine(key: key, written: content, quoted: quoted))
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
