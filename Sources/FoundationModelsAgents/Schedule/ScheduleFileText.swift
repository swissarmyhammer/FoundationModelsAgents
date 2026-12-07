import FoundationModelsExtras

/// One change of a top-level key of a schedule frontmatter.
struct ScheduleKeyChange {
    /// The key as the file writes it.
    let key: String

    /// The new value, or `nil` to remove the key.
    let value: FrontmatterValue?

    /// The change of the line edit of Extras.
    var change: FrontmatterChange {
        value.map { value in .set(key, value) } ?? .remove(key)
    }
}

/// Makes and changes the text of a `SCHEDULE.md` with the one line edit of
/// Extras (`FrontmatterLineEdit`), which `AgentFileText` also uses.
///
/// The edit replaces only the lines of each changed key. Each other byte of
/// the file stays: each comment, the order of the keys, and the form of each
/// other value. A new key goes after the last line of the frontmatter, in
/// the order of the changes. A frontmatter that the edit cannot change by
/// its lines gives a ``FrontmatterEditError``, and never a frontmatter that
/// is written again: a flow mapping (`{a: 1}`), and a text that the reader
/// reads only after its colon retry. ``refusal(of:in:)`` gives the words for
/// the person who must correct the file.
enum ScheduleFileText {
    /// The text of a new `SCHEDULE.md`.
    ///
    /// The keys go in first, and the prompt after them. Thus a prompt that
    /// starts with a `---` line stays the body.
    ///
    /// - Parameters:
    ///   - changes: The keys of the new file, in their order. A change with
    ///     no value writes no key.
    ///   - prompt: The body.
    /// - Returns: The full text of the file.
    /// - Throws: The ``FrontmatterEditError`` of the line edit.
    static func make(_ changes: [ScheduleKeyChange], prompt: String) throws(FrontmatterEditError) -> String {
        let frontmatter = try FrontmatterLineEdit.edited("", changes: changes.map(\.change))
        return try FrontmatterLineEdit.edited(frontmatter, changes: [], body: prompt)
    }

    /// The text of an existing `SCHEDULE.md` with changed keys and an
    /// optional new body.
    ///
    /// - Parameters:
    ///   - text: The full text of the current file.
    ///   - changes: The changed keys.
    ///   - prompt: The new body, or `nil` to keep the body.
    /// - Returns: The full new text.
    /// - Throws: The ``FrontmatterEditError`` of the line edit.
    static func changed(
        _ text: String, with changes: [ScheduleKeyChange], prompt: String?
    ) throws(FrontmatterEditError) -> String {
        try FrontmatterLineEdit.edited(text, changes: changes.map(\.change), body: prompt)
    }

    /// Gives the reason of a refused edit of a `SCHEDULE.md`, for the
    /// corrective of the writer.
    ///
    /// - Parameters:
    ///   - error: The error of the line edit.
    ///   - text: The full text of the file that the edit refused.
    /// - Returns: The reason (`FrontmatterEditRefusal`).
    static func refusal(of error: FrontmatterEditError, in text: String) -> String {
        FrontmatterEditRefusal.reason(
            for: error, frontmatter: FrontmatterDocument.split(text: text).frontmatter,
            retryingKeys: ScheduleFrontmatterField.colonRetryKeys)
    }
}
