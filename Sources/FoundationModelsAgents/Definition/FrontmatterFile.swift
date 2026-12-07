import FoundationModelsExtras

/// The text of a new catalog file from the one line edit of Extras
/// (`FrontmatterLineEdit`). `AgentFileText` and `ScheduleFileText` make
/// each new file with it.
enum FrontmatterFile {
    /// The text of a new file: a frontmatter with the keys of the changes,
    /// and then the body.
    ///
    /// The keys go in first, and the body after them. A text with no
    /// frontmatter is all body for the line edit, thus a body that starts
    /// with a `---` line would else read as a frontmatter; here it stays the
    /// body.
    ///
    /// - Parameters:
    ///   - changes: The keys of the new file, in their order.
    ///   - body: The body.
    /// - Returns: The full text of the file.
    /// - Throws: The ``FrontmatterEditError`` of the line edit.
    static func make(changes: [FrontmatterChange], body: String) throws(FrontmatterEditError) -> String {
        let frontmatter = try FrontmatterLineEdit.edited("", changes: changes)
        return try FrontmatterLineEdit.edited(frontmatter, changes: [], body: body)
    }
}
