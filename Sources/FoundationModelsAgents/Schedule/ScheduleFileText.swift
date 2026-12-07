import FoundationModelsExtras
import Yams

/// One change of a top-level key of a schedule frontmatter.
struct ScheduleKeyChange {
    /// The key as the file writes it.
    let key: String

    /// The new value, or `nil` to remove the key.
    let value: Node?
}

/// Makes and changes the text of a `SCHEDULE.md`, and keeps each line of the
/// frontmatter that a change does not touch.
///
/// `AgentFileText` writes the whole frontmatter again from its YAML node, and
/// the YAML parser gives no comments, thus that write loses each comment. A
/// schedule edit replaces only the lines of each changed key: the parser
/// gives the line of each top-level key. Each other line stays as it is, with
/// its comments. A comment line in the lines of a changed key, and a comment
/// at the end of such a line, also stay.
enum ScheduleFileText {
    /// One top-level key of a frontmatter and its lines.
    private struct Entry {
        /// The key as the file writes it.
        let key: String

        /// The value of the key.
        let value: Node

        /// The lines of the key, its value, and the comment lines in it.
        /// The comment lines and the blank lines after the value are not in
        /// it.
        let lines: Range<Int>
    }

    /// The fence line that opens and closes the frontmatter block.
    private static let fence = "---"

    /// The character between two lines.
    private static let newline = "\n"

    /// The character that starts a YAML comment.
    private static let commentStart: Character = "#"

    /// The text of a new `SCHEDULE.md`.
    ///
    /// - Parameters:
    ///   - changes: The keys of the new file, in their order. A change with
    ///     no value writes no key.
    ///   - prompt: The body.
    /// - Returns: The full text of the file.
    /// - Throws: An error of the YAML emitter.
    static func make(_ changes: [ScheduleKeyChange], prompt: String) throws -> String {
        try changed(joined(frontmatter: [], body: ""), with: changes, prompt: prompt) ?? ""
    }

    /// The text of an existing `SCHEDULE.md` with changed keys and an
    /// optional new body.
    ///
    /// Only the lines of a changed key change. A new key goes after the last
    /// line of the frontmatter, in the order of `changes`. A frontmatter in
    /// the flow style (`{a: 1}`) has no lines for each key, thus it is
    /// written again from its YAML node. A text that parses only after the
    /// colon retry of the reader is changed in its retried form.
    ///
    /// - Parameters:
    ///   - text: The full text of the current file.
    ///   - changes: The changed keys.
    ///   - prompt: The new body, or `nil` to keep the body.
    /// - Returns: The full new text, or `nil` when a key must change and the
    ///   frontmatter is absent or is not a YAML mapping.
    /// - Throws: An error of the YAML emitter.
    static func changed(_ text: String, with changes: [ScheduleKeyChange], prompt: String?) throws -> String? {
        let document = FrontmatterDocument.split(text: text)
        let body = prompt ?? document.body
        guard !changes.isEmpty else {
            return document.frontmatter.map { frontmatter in joined(frontmatter: lines(of: frontmatter), body: body) }
                ?? body
        }
        guard let frontmatter = document.frontmatter, let parsed = topLevelMapping(of: frontmatter) else {
            return nil
        }
        let lines = lines(of: parsed.text)
        guard parsed.mapping.style != .flow, let entries = entries(of: parsed.mapping, in: lines) else {
            return joined(frontmatter: try serialized(parsed.mapping, with: changes), body: body)
        }
        return joined(frontmatter: try changedLines(lines, entries: entries, with: changes), body: body)
    }

    /// Gives the lines of the frontmatter with each change.
    ///
    /// - Parameters:
    ///   - lines: The lines of the frontmatter.
    ///   - entries: The top-level keys, in the order of the lines.
    ///   - changes: The changed keys.
    /// - Returns: The new lines.
    /// - Throws: An error of the YAML emitter.
    private static func changedLines(
        _ lines: [String], entries: [Entry], with changes: [ScheduleKeyChange]
    ) throws -> [String] {
        var changesByKey = Dictionary(changes.map { ($0.key, $0) }) { _, last in last }
        var output: [String] = []
        var cursor = 0
        for entry in entries {
            output += lines[cursor..<entry.lines.lowerBound]
            cursor = entry.lines.upperBound
            guard changesByKey.keys.contains(entry.key) else {
                output += lines[entry.lines]
                continue
            }
            // A later copy of the same key is removed: the first copy holds
            // the new value.
            let value = changesByKey[entry.key]?.value
            changesByKey[entry.key] = ScheduleKeyChange(key: entry.key, value: nil)
            output += try replacement(of: entry, in: lines, with: value)
        }
        output += lines[cursor...]
        let newKeys = Set(entries.map(\.key))
        for change in changes where !newKeys.contains(change.key) {
            output += try change.value.map { value in try serializedLines(key: change.key, value: value) } ?? []
        }
        return output
    }

    /// Gives the lines that take the place of the lines of one key.
    ///
    /// Each comment of the old lines stays: a comment line in the value
    /// stays as it is, before the new lines. A comment at the end of the key
    /// line goes to the end of the new line when the new value is one line,
    /// and else on a line of its own. A block scalar (`|` or `>`) holds no
    /// comment line, because each of its lines is text.
    ///
    /// - Parameters:
    ///   - entry: The key.
    ///   - lines: The lines of the frontmatter.
    ///   - value: The new value, or `nil` to remove the key.
    /// - Returns: The new lines.
    /// - Throws: An error of the YAML emitter.
    private static func replacement(of entry: Entry, in lines: [String], with value: Node?) throws -> [String] {
        let keyLine = lines[entry.lines.lowerBound]
        let valueLines = lines[entry.lines.dropFirst()]
        let isBlockScalar = entry.value.scalar.map { $0.style == .literal || $0.style == .folded } ?? false
        var kept = isBlockScalar ? [] : valueLines.compactMap(commentLine)
        let keyComment = trailingComment(of: keyLine)
        guard let value else {
            return kept + [keyComment.map(trimmedLeading)].compactMap { $0 }
        }
        var newLines = try serializedLines(key: entry.key, value: value)
        if let keyComment {
            if newLines.count == 1 {
                newLines[0] += keyComment
            } else {
                kept.append(trimmedLeading(keyComment))
            }
        }
        return kept + newLines
    }

    /// Gives the comment of one line of a value.
    ///
    /// - Parameter line: The line.
    /// - Returns: The line when it is a comment line, the comment alone when
    ///   the line ends with one, or `nil`.
    private static func commentLine(_ line: String) -> String? {
        if trimmedLeading(line).first == commentStart {
            return line
        }
        return trailingComment(of: line).map(trimmedLeading)
    }

    /// Gives the comment at the end of a line, with the white space before
    /// it.
    ///
    /// A `#` after white space starts a comment, but not in a quoted text.
    /// The line without the comment must parse to the same value as the
    /// full line: thus a `#` in quotes is not a comment.
    ///
    /// - Parameter line: The line.
    /// - Returns: The comment, or `nil` when the line has none.
    private static func trailingComment(of line: String) -> String? {
        guard let full = try? Yams.compose(yaml: line) else {
            return nil
        }
        for index in line.indices where line[index] == commentStart && index > line.startIndex {
            let before = line[..<index]
            guard before.last?.isWhitespace == true else {
                continue
            }
            let valueEnd = before.lastIndex { !$0.isWhitespace }.map(line.index(after:)) ?? line.startIndex
            if let prefix = try? Yams.compose(yaml: String(line[..<valueEnd])), prefix == full {
                return String(line[valueEnd...])
            }
        }
        return nil
    }

    /// The top-level keys of a mapping, with their lines.
    ///
    /// - Parameters:
    ///   - mapping: The top-level mapping of the frontmatter.
    ///   - lines: The lines of the frontmatter.
    /// - Returns: The keys in the order of the lines, or `nil` when a key
    ///   has no line at the start of a line: the mapping then has no lines
    ///   for each key.
    private static func entries(of mapping: Node.Mapping, in lines: [String]) -> [Entry]? {
        let starts = mapping.map { pair in pair.key.mark.map { ($0.line - 1, $0.column) } }
        guard starts.allSatisfy({ $0?.1 == 1 }) else {
            return nil
        }
        let firstLines = starts.compactMap { $0?.0 }
        return mapping.enumerated().map { index, pair in
            let end = index + 1 < firstLines.count ? firstLines[index + 1] : lines.count
            let last = (firstLines[index]..<end).last { lineIndex in !isTrailingLine(lines[lineIndex]) }
            return Entry(
                key: pair.key.string ?? "", value: pair.value,
                lines: firstLines[index]..<((last ?? firstLines[index]) + 1))
        }
    }

    /// Tells whether a line after a value belongs to no key: a blank line, or
    /// a comment line at the start of the line.
    ///
    /// - Parameter line: The line.
    /// - Returns: `true` for such a line.
    private static func isTrailingLine(_ line: String) -> Bool {
        line.allSatisfy(\.isWhitespace) || line.first == commentStart
    }

    /// The frontmatter written again from its mapping with each change.
    ///
    /// - Parameters:
    ///   - mapping: The top-level mapping.
    ///   - changes: The changed keys.
    /// - Returns: The lines of the new frontmatter.
    /// - Throws: An error of the YAML emitter.
    private static func serialized(_ mapping: Node.Mapping, with changes: [ScheduleKeyChange]) throws -> [String] {
        var changed = Node.Mapping(mapping.map { ($0.key, $0.value) })
        for change in changes {
            changed[change.key] = change.value
        }
        return lines(of: try Yams.serialize(node: .mapping(changed)))
    }

    /// The lines of one key and its value, as the YAML emitter writes them.
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - value: The value.
    /// - Returns: The lines.
    /// - Throws: An error of the YAML emitter.
    private static func serializedLines(key: String, value: Node) throws -> [String] {
        lines(of: try Yams.serialize(node: .mapping(Node.Mapping([(Node(key), value)]))))
    }

    /// The top-level mapping of a frontmatter, and the text that gave it: the
    /// text of the file, or the text of the colon retry of the reader.
    ///
    /// - Parameter frontmatter: The YAML text between the fences.
    /// - Returns: The mapping, empty for an empty text, and the text. `nil`
    ///   when the text is not a YAML mapping.
    private static func topLevelMapping(of frontmatter: String) -> (mapping: Node.Mapping, text: String)? {
        FrontmatterColonRetry.parse(frontmatter, retryingKeys: ScheduleFrontmatterField.colonRetryKeys) { text in
            guard case .mapping(let mapping) = try Yams.compose(yaml: text) ?? .mapping([:]) else {
                return nil
            }
            return (mapping, text)
        }?.value
    }

    /// The lines of a text. The newline at the end of the text gives no empty
    /// last line.
    ///
    /// - Parameter text: The text.
    /// - Returns: The lines.
    private static func lines(of text: String) -> [String] {
        let lines = text.components(separatedBy: newline)
        return lines.last == "" ? Array(lines.dropLast()) : lines
    }

    /// The text with no white space at its start.
    ///
    /// - Parameter text: The text.
    /// - Returns: The text from its first character that is not white space.
    private static func trimmedLeading(_ text: String) -> String {
        String(text.drop { $0.isWhitespace })
    }

    /// The frontmatter block and the body as one text.
    ///
    /// - Parameters:
    ///   - frontmatter: The lines between the fences.
    ///   - body: The body.
    /// - Returns: The full text of the file.
    private static func joined(frontmatter: [String], body: String) -> String {
        ([fence] + frontmatter + [fence]).joined(separator: newline) + newline + body
    }
}
