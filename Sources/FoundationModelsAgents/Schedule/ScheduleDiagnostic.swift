import FoundationModelsExtras

/// One finding of the read of the schedule files.
///
/// The shape is the shape of ``AgentDiagnostic``: a code, a severity, the id
/// of the schedule when it is known, the provenance of the file, and a
/// message. A diagnostic never stops the read of a different file.
public struct ScheduleDiagnostic: Sendable, Equatable {
    /// How serious a diagnostic is. A `skip` means that the schedule did not
    /// load. A `warning` comes with a schedule that loads, possibly off. An
    /// `advisory` does not change how the schedule loads.
    public typealias Severity = AgentDiagnostic.Severity

    /// The file that a diagnostic is about. Its `layerIndex` is the position
    /// of the layer in the local layers of the build, lowest precedence
    /// first. Its `marketplace` is always `nil`: a marketplace layer gives no
    /// schedule.
    public typealias Provenance = AgentDiagnostic.Provenance

    /// What a diagnostic is about, as a fixed code.
    ///
    /// The message of a diagnostic is text for a person, and it can change. A
    /// client keys on the code. The raw value is the code in `UPPER_SNAKE`,
    /// qualifier first. A new finding gets a new case; the raw value of a
    /// case does not change.
    public enum Code: String, Sendable, Equatable, CaseIterable {
        // MARK: The read of a file

        /// The name of a schedule folder is not a valid id. The file is
        /// skipped.
        case invalidID = "INVALID_ID"

        /// The file has no frontmatter block, or its frontmatter did not
        /// decode to a mapping. The file is skipped.
        case noFrontmatter = "NO_FRONTMATTER"

        /// The schedule document is a placeholder of a sync engine. The
        /// schedule is skipped until the file is local.
        case notLocal = "NOT_LOCAL"

        /// The coordinated read of the schedule document failed. The
        /// schedule is skipped.
        case failedRead = "FAILED_READ"

        /// The frontmatter did not decode, also after the colon retry, and
        /// the reader tells why. The no-frontmatter skip follows.
        case decodeFailure = "DECODE_FAILURE"

        /// A note of the decode of the frontmatter: a value that the colon
        /// retry put in quotes.
        case decodeNote = "DECODE_NOTE"

        // MARK: The layers

        /// A higher layer holds a copy of the same schedule, and hides the
        /// copy of this layer.
        case hiddenCopy = "HIDDEN_COPY"

        // MARK: The frontmatter and the body

        /// The value of a known key has the wrong type. The schedule is
        /// skipped.
        case wrongType = "WRONG_TYPE"

        /// The frontmatter has no `schedule`. The schedule is skipped.
        case missingSchedule = "MISSING_SCHEDULE"

        /// The `schedule` value is not a direct form that a schedule can
        /// take. The schedule is skipped.
        case invalidSchedule = "INVALID_SCHEDULE"

        /// The value of `timeZone`, `until`, `count`, `agent`, `folder` or
        /// `notify` does not read. The schedule is skipped.
        case invalidValue = "INVALID_VALUE"

        /// The body holds no prompt. The schedule is skipped.
        case missingPrompt = "MISSING_PROMPT"

        /// A key that this package does not know. The key is ignored.
        case unknownKey = "UNKNOWN_KEY"

        /// A `folder` of a schedule of a project layer. The key is ignored:
        /// such a schedule starts in its project folder.
        case ignoredFolder = "IGNORED_FOLDER"

        /// The schedule has `enabled: false`. It is in the catalog, and it is
        /// off.
        case disabledSchedule = "DISABLED_SCHEDULE"

        /// The `enabled` value is not `true` or `false`. The schedule is in
        /// the catalog, and it is off.
        case invalidEnabled = "INVALID_ENABLED"

        // MARK: The facts file

        /// The facts entry of a schedule has `enabled`. The file of each
        /// schedule holds `enabled`, thus the entry value is ignored. The raw
        /// value is `CatalogTags.Code.ignoredFactsEnabled` of
        /// FoundationModelsExtras; a raw value must be a literal.
        case ignoredFactsEnabled = "IGNORED_FACTS_ENABLED"

        /// The facts file has an entry for an id that is no schedule. The
        /// entry stays. The raw value is `CatalogTags.Code.factsOrphan`.
        case factsOrphan = "FACTS_ORPHAN"

        /// The facts file does not parse, thus no schedule has its facts. The
        /// raw value is `CatalogTags.Code.factsInvalid`.
        case factsInvalid = "FACTS_INVALID"
    }

    /// What this diagnostic is about.
    public let code: Code

    /// How serious this diagnostic is.
    public let severity: Severity

    /// The id of the schedule, or `nil` when the folder name is not a valid
    /// id.
    public let schedule: String?

    /// The file that this diagnostic is about.
    public let provenance: Provenance

    /// The text of the diagnostic.
    public let message: String
}

extension ScheduleDiagnostic {
    /// Makes the diagnostic of a finding of the facts file.
    ///
    /// - Parameters:
    ///   - finding: The finding of `CatalogItemFacts`.
    ///   - provenance: The facts file and its layer.
    /// - Returns: The diagnostic, or `nil` for a code that ``Code`` does not
    ///   have.
    init?(_ finding: CatalogDiagnostic, provenance: Provenance) {
        guard let code = Code(rawValue: finding.code) else {
            return nil
        }
        self.init(
            code: code, severity: Severity(finding.severity), schedule: finding.id?.text, provenance: provenance,
            message: finding.message)
    }
}
