import FoundationModelsExtras

/// The separate fields of an `AGENT.md` that the `agents` endpoint (D190) and
/// the write operations of the `agents` tool write. A field that is `nil` does
/// not change.
struct AgentFileFields: Sendable {
    /// The `name` key: the display name.
    var name: String?

    /// The `description` key.
    var description: String?

    /// The `model` key.
    var model: String?

    /// The `color` key.
    var color: String?

    /// The `background` key.
    var background: Bool?

    /// The `enabled` key: `false` turns the agent off.
    var enabled: Bool?

    /// The Markdown body, or `nil` for no change.
    var body: String?

    /// `true` when no field changes.
    var isEmpty: Bool {
        !changesKeys && body == nil
    }

    /// `true` when a key of the frontmatter changes.
    var changesKeys: Bool {
        name != nil || description != nil || model != nil || color != nil || background != nil || enabled != nil
    }
}

/// Makes and changes the text of an `AGENT.md` from its fields.
///
/// A call of the `agents` endpoint or of the `agents` tool can give the
/// separate fields of an agent in place of the full text of the file. This
/// type turns the fields into the full text, and `AgentWriter` then writes
/// that text.
///
/// The text comes from the one line edit of Extras (`FrontmatterLineEdit`),
/// which `ScheduleFileText` also uses. The edit replaces only the lines of
/// each changed key. Each other byte of the file stays: each comment, the
/// order of the keys, and the form of each other value. A frontmatter that
/// the edit cannot change by its lines gives a ``FrontmatterEditError``, and
/// never a frontmatter that is written again: a flow mapping (`{a: 1}`), and
/// a text that the reader reads only after its colon retry.
/// ``refusal(of:frontmatter:)`` gives the words for the person who must
/// correct the file.
enum AgentFileText {
    /// Each text key of ``AgentFileFields``, in the order of a new file.
    private static let textKeys: [(key: String, value: KeyPath<AgentFileFields, String?>)] = [
        ("name", \.name), ("description", \.description), ("model", \.model), ("color", \.color),
    ]

    /// Each boolean key of ``AgentFileFields``, in the order of a new file.
    private static let flagKeys: [(key: String, value: KeyPath<AgentFileFields, Bool?>)] = [
        ("background", \.background), (FrontmatterEnablement.key, \.enabled),
    ]

    /// The text of a new `AGENT.md`: a frontmatter block with each field
    /// that is not `nil`, and then the body.
    ///
    /// The keys go in first, and the body after them. Thus a body that
    /// starts with a `---` line stays the body.
    ///
    /// - Parameter fields: The fields of the new agent.
    /// - Returns: The full text of the file.
    /// - Throws: The ``FrontmatterEditError`` of the line edit.
    static func make(_ fields: AgentFileFields) throws(FrontmatterEditError) -> String {
        let frontmatter = try FrontmatterLineEdit.edited("", changes: changes(of: fields))
        return try FrontmatterLineEdit.edited(frontmatter, changes: [], body: newBody(of: fields) ?? "")
    }

    /// The text of an existing `AGENT.md` with the fields that are not `nil`.
    ///
    /// A change of a frontmatter field changes only the lines of its key.
    /// With no new body, the body text stays as it is.
    ///
    /// - Parameters:
    ///   - text: The full text of the current file.
    ///   - fields: The new fields.
    /// - Returns: The full new text.
    /// - Throws: The ``FrontmatterEditError`` of the line edit.
    static func changed(_ text: String, with fields: AgentFileFields) throws(FrontmatterEditError) -> String {
        try FrontmatterLineEdit.edited(text, changes: changes(of: fields), body: newBody(of: fields))
    }

    /// Gives the reason of a refused edit of an `AGENT.md`, for the
    /// corrective of the writer.
    ///
    /// - Parameters:
    ///   - error: The error of the line edit.
    ///   - frontmatter: The YAML text between the fences of the file that
    ///     the edit refused, or `nil` when the file has none.
    /// - Returns: The reason (`FrontmatterEditRefusal`).
    static func refusal(of error: FrontmatterEditError, frontmatter: String?) -> String {
        FrontmatterEditRefusal.reason(
            for: error, frontmatter: frontmatter, retryingKeys: AgentFrontmatter.colonRetryKeys)
    }

    /// The changes of the keys of the fields that are not `nil`, in the
    /// order of a new file. A text is written plain when YAML reads the
    /// plain form back as the same text, and else in double quotes.
    ///
    /// - Parameter fields: The new fields.
    /// - Returns: The changes.
    private static func changes(of fields: AgentFileFields) -> [FrontmatterChange] {
        let texts = textKeys.compactMap { key, value in
            fields[keyPath: value].map { FrontmatterChange.set(key, .scalar($0)) }
        }
        let flags = flagKeys.compactMap { key, value in
            fields[keyPath: value].map { FrontmatterChange.set(key, .boolean($0)) }
        }
        return texts + flags
    }

    /// The new body of the fields, with a newline at its end.
    ///
    /// - Parameter fields: The new fields.
    /// - Returns: The body, or `nil` when the fields have none. An empty
    ///   body stays empty.
    private static func newBody(of fields: AgentFileFields) -> String? {
        fields.body.map { body in body.isEmpty || body.hasSuffix("\n") ? body : body + "\n" }
    }
}
