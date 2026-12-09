import FoundationModelsExtras

/// The raw frontmatter of one schedule file.
///
/// Each field holds the value as the file writes it. This type does not
/// check a value: `ScheduleDefinitionRules` applies the rules. A field is
/// `nil` when the file does not write the key, when the value is null, or
/// when the value has the wrong type. A wrong type also puts the key and
/// its value into `wrongTypeFields`.
struct ScheduleFrontmatter: Sendable, Equatable {
    /// The `title` key: the name to show.
    var title: String?

    /// The `schedule` key: a direct form of a schedule.
    var schedule: String?

    /// The `scheduleText` key: the English text that a model read.
    var scheduleText: String?

    /// The `timeZone` key: the IANA name of a time zone.
    var timeZone: String?

    /// The `agent` key: the id of the agent of each firing.
    var agent: String?

    /// The `until` key: an ISO 8601 date and time.
    var until: String?

    /// The `count` key: the most firings.
    var count: Int?

    /// The `tags` key: the tags of the schedule.
    var tags: [String]?

    /// The `folder` key: the path of the folder of a firing.
    var folder: String?

    /// The `machine` key: the id of the one Mac that fires the schedule.
    var machine: String?

    /// The `machineName` key: the display name of the Mac of `machine`.
    var machineName: String?

    /// The `notify` key: the id of a session.
    var notify: String?

    /// The `enabled` key: whether the schedule is on. It is on when the key
    /// is absent. A value that is not `true` or `false` turns the schedule
    /// off.
    var enablement: FrontmatterEnablement = .enabled

    /// The keys that this package does not know, with their values. They are
    /// kept for the advisories.
    var unknownFields: [String: YAMLValue] = [:]

    /// The keys whose value has the wrong type, with the value as the file
    /// writes it. A YAML list with an item that is not text also puts its key
    /// here.
    var wrongTypeFields: [String: YAMLValue] = [:]

    /// The decode notes: a colon retry.
    var notes: [String] = []

    /// Decodes the raw frontmatter text of one schedule file.
    ///
    /// The signature is the `decode` of `FrontmatterDocumentStack`. The parse
    /// is `YAMLValue.parse(_:)`. The decode never throws.
    ///
    /// When the text does not parse, the decode retries one time with the
    /// colon retry of the agent file: it puts an unquoted value of a
    /// free-text key (`ScheduleFrontmatterField.colonRetryKeys`) in quotes.
    /// A retry that succeeds adds one note.
    ///
    /// - Parameter yaml: The text between the `---` fences.
    /// - Returns: The frontmatter. An empty text gives a frontmatter with no
    ///   fields. `nil` when the text does not parse after the retry, or when
    ///   its top level is not a mapping.
    static func decode(_ yaml: String) -> ScheduleFrontmatter? {
        FrontmatterValueReader.decodedMapping(of: yaml, retryingKeys: ScheduleFrontmatterField.colonRetryKeys)
            .map { decoded in
                var frontmatter = ScheduleFrontmatterReader.read(decoded.fields)
                frontmatter.notes = decoded.notes
                return frontmatter
            }
    }
}
