import Foundation
import FoundationModelsExtras

/// Reads the typed values of the keys of one frontmatter mapping.
///
/// Each read gives the value when it has the type of its key. A value of the
/// wrong type gives `nil`, and the reader records its key in
/// ``wrongTypeKeys``. A null value gives `nil` and records nothing. The agent
/// reader (`AgentFrontmatterReader`) and the schedule reader
/// (`ScheduleFrontmatterReader`) use this one reader.
struct FrontmatterValueReader {
    /// The keys whose value has the wrong type, in the order of the reads.
    /// A YAML list with an item that is not text also puts its key here.
    private(set) var wrongTypeKeys: [String] = []

    /// The value of each key of ``wrongTypeKeys``, as the file writes it, for
    /// a message that names the bad value.
    private(set) var wrongTypeValues: [String: YAMLValue] = [:]

    /// Splits a comma-separated text into its entries.
    ///
    /// A comma in parentheses does not split, thus `Agent(a, b)` stays one
    /// entry. Each entry is trimmed, and an empty entry is removed.
    ///
    /// - Parameter text: The text of the value.
    /// - Returns: The entries in their order.
    static func entries(inCommaSeparated text: String) -> [String] {
        var entries: [String] = []
        var current = ""
        var depth = 0
        for character in text {
            if character == "," && depth == 0 {
                entries.append(current)
                current = ""
                continue
            }
            if character == "(" {
                depth += 1
            } else if character == ")" {
                depth = max(depth - 1, 0)
            }
            current.append(character)
        }
        entries.append(current)
        return entries.map(Self.trimmed).filter { !$0.isEmpty }
    }

    /// Parses a frontmatter text, and gives its top-level mapping, with the
    /// colon retry (`FrontmatterColonRetry`) when the text does not parse.
    ///
    /// The agent file and the schedule file decode with this one function.
    ///
    /// - Parameters:
    ///   - yaml: The text between the `---` fences.
    ///   - keys: The keys whose value the retry can put in quotes.
    /// - Returns: The mapping and the decode notes: one note when the retry
    ///   made the decode succeed. `nil` when the text does not parse after
    ///   the retry, or when its top level is not a mapping.
    static func decodedMapping(
        of yaml: String, retryingKeys keys: [String]
    ) -> (fields: [String: YAMLValue], notes: [String])? {
        if let fields = topLevelMapping(of: yaml) {
            return (fields, [])
        }
        guard let retry = FrontmatterColonRetry.quoting(keys: keys, in: yaml),
            let fields = topLevelMapping(of: retry.text)
        else {
            return nil
        }
        return (fields, [FrontmatterColonRetry.note(quoting: retry.quotedKeys)])
    }

    /// Parses a frontmatter text, and gives its top-level mapping.
    ///
    /// The parse is `YAMLValue.parse(_:)`, which uses Yams.
    ///
    /// - Parameter yaml: The text between the `---` fences.
    /// - Returns: The mapping. An empty text gives an empty mapping. `nil`
    ///   when the text does not parse, or when its top level is not a
    ///   mapping.
    private static func topLevelMapping(of yaml: String) -> [String: YAMLValue]? {
        guard let tree = try? YAMLValue.parse(yaml) else {
            return nil
        }
        switch tree {
        case .null:
            return [:]
        case .dictionary(let fields):
            return fields
        case .string, .int, .double, .bool, .array:
            return nil
        }
    }

    /// Removes the white space at the two ends of `text`.
    ///
    /// - Parameter text: The text to trim.
    /// - Returns: The trimmed text.
    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Reads a text value.
    ///
    /// - Parameters:
    ///   - value: The value of the key.
    ///   - key: The key, for `wrongTypeKeys`.
    /// - Returns: The text, or `nil` for null or for the wrong type.
    mutating func text(_ value: YAMLValue, for key: String) -> String? {
        switch value {
        case .null: return nil
        case .string(let text): return text
        case .int, .double, .bool, .array, .dictionary: return wrongType(value, of: key)
        }
    }

    /// Reads a list value: a comma-separated text or a YAML list of text.
    ///
    /// - Parameters:
    ///   - value: The value of the key.
    ///   - key: The key, for `wrongTypeKeys`.
    /// - Returns: The entries, or `nil` for null or for the wrong type.
    mutating func list(_ value: YAMLValue, for key: String) -> [String]? {
        switch value {
        case .null: return nil
        case .string(let text): return Self.entries(inCommaSeparated: text)
        case .array(let items): return listEntries(items, for: key)
        case .int, .double, .bool, .dictionary: return wrongType(value, of: key)
        }
    }

    /// Reads the items of a YAML list. An item that is not text is left out,
    /// and the reader records the key of the list one time.
    ///
    /// - Parameters:
    ///   - items: The items of the list.
    ///   - key: The key, for `wrongTypeKeys`.
    /// - Returns: The trimmed text items that are not empty.
    private mutating func listEntries(_ items: [YAMLValue], for key: String) -> [String] {
        let texts = items.compactMap { item -> String? in
            guard case .string(let text) = item else { return nil }
            return text
        }
        if texts.count != items.count {
            recordWrongType(.array(items), of: key)
        }
        return texts.map(Self.trimmed).filter { !$0.isEmpty }
    }

    /// Reads a whole-number value.
    ///
    /// - Parameters:
    ///   - value: The value of the key.
    ///   - key: The key, for `wrongTypeKeys`.
    /// - Returns: The number, or `nil` for null or for the wrong type.
    mutating func wholeNumber(_ value: YAMLValue, for key: String) -> Int? {
        switch value {
        case .null: return nil
        case .int(let number): return number
        case .string, .double, .bool, .array, .dictionary: return wrongType(value, of: key)
        }
    }

    /// Reads a `true` or `false` value.
    ///
    /// - Parameters:
    ///   - value: The value of the key.
    ///   - key: The key, for `wrongTypeKeys`.
    /// - Returns: The flag, or `nil` for null or for the wrong type.
    mutating func flag(_ value: YAMLValue, for key: String) -> Bool? {
        switch value {
        case .null: return nil
        case .bool(let flag): return flag
        case .string, .int, .double, .array, .dictionary: return wrongType(value, of: key)
        }
    }

    /// Records `key` as a key of the wrong type, and gives no value.
    ///
    /// - Parameters:
    ///   - value: The value of the key, as the file writes it.
    ///   - key: The key whose value has the wrong type.
    /// - Returns: `nil`, because the value is ignored.
    private mutating func wrongType<Value>(_ value: YAMLValue, of key: String) -> Value? {
        recordWrongType(value, of: key)
        return nil
    }

    /// Records `key` in `wrongTypeKeys`, and its value in `wrongTypeValues`.
    ///
    /// - Parameters:
    ///   - value: The value of the key, as the file writes it.
    ///   - key: The key whose value has the wrong type.
    private mutating func recordWrongType(_ value: YAMLValue, of key: String) {
        wrongTypeKeys.append(key)
        wrongTypeValues[key] = value
    }
}

extension YAMLValue {
    /// The text of this value in the YAML flow form, for a message: a text
    /// as it is, a list as `[a, b]`, and a mapping as `{a: b}` in sorted key
    /// order.
    var flowText: String {
        switch self {
        case .string(let text): text
        case .int(let number): String(number)
        case .double(let number): String(number)
        case .bool(let flag): String(flag)
        case .null: "null"
        case .array(let items): "[\(items.map(\.flowText).joined(separator: ", "))]"
        case .dictionary(let fields):
            "{\(fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.flowText)" }.joined(separator: ", "))}"
        }
    }
}
