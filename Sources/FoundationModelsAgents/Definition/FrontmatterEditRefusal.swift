import FoundationModelsExtras
import Yams

/// The words of a refused line edit of a frontmatter: what is wrong in the
/// file, and what a person must correct.
///
/// The writers change a frontmatter with the one line edit of Extras
/// (`FrontmatterLineEdit`). The edit changes only the lines of a changed key,
/// thus each comment stays. It never writes a frontmatter again from its
/// parsed form, because that loses each comment. Thus a frontmatter that the
/// edit cannot change by its lines stops the write, and a person corrects
/// the file. The reason tells the person what to correct.
enum FrontmatterEditRefusal {
    /// Gives the reason of a refused edit, as a sentence for a corrective.
    ///
    /// A frontmatter that the reader reads only after the colon retry
    /// (`FrontmatterColonRetry`) is not YAML for the edit. The reason then
    /// names each line that the retry puts in quotes, and its quoted form.
    ///
    /// - Parameters:
    ///   - error: The error of the line edit.
    ///   - frontmatter: The YAML text between the fences of the current file,
    ///     or `nil` when the file has none.
    ///   - keys: The keys whose value the colon retry of the reader can put
    ///     in quotes.
    /// - Returns: The reason. It starts in lower case and ends with a period.
    static func reason(for error: FrontmatterEditError, frontmatter: String?, retryingKeys keys: [String]) -> String {
        switch error {
        case .flowMapping:
            return "it is one flow mapping, such as '{a: 1}', thus its keys have no lines of their own. "
                + "Write each key on a line of its own."
        case .notParsable(let reason):
            return frontmatter.flatMap { retryReason(of: $0, retryingKeys: keys) } ?? "\(reason)."
        case .checkFailed(let key):
            return "the new value of '\(key)' does not read back from the new frontmatter, "
                + "or another key would get a different value."
        }
    }

    /// Gives the reason for a frontmatter that is YAML only after the colon
    /// retry.
    ///
    /// - Parameters:
    ///   - frontmatter: The YAML text between the fences.
    ///   - keys: The keys whose value the colon retry can put in quotes.
    /// - Returns: The reason that names each quoted line, or `nil` when the
    ///   retry changes no line or its text is not YAML either.
    private static func retryReason(of frontmatter: String, retryingKeys keys: [String]) -> String? {
        guard let retry = FrontmatterColonRetry.quoting(keys: keys, in: frontmatter),
            (try? Yams.compose(yaml: retry.text)) != nil
        else {
            return nil
        }
        let sentences = retry.lines.map { line in
            "line '\(line.written)' reads as YAML only with its value in double quotes. Write it as '\(line.quoted)'."
        }
        return "the " + sentences.joined(separator: " The ")
    }
}
