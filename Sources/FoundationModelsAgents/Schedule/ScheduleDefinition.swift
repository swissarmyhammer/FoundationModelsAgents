import Foundation
import FoundationModelsExtras
import ULID

/// One schedule that loaded: the checked keys of one
/// `<layer root>/schedules/<id>/SCHEDULE.md`, and its prompt.
///
/// The folder name is the id. The frontmatter tells when the schedule fires
/// and with which agent. The body is the prompt of each firing. A schedule
/// with a key that does not read does not load: the read gives a
/// ``ScheduleDiagnostic`` with the severity `skip` in place of it.
///
/// A definition is the file only. The state of a schedule (its next firing,
/// its runs) is not here, and the file never holds it.
public struct ScheduleDefinition: Sendable {
    /// The id of the schedule: the name of its folder.
    public let id: String

    /// The `title` key: the name to show, or `nil` when the key is absent or
    /// holds no text.
    public let title: String?

    /// The name of the schedule as a person reads it: its ``title``, or its
    /// ``id`` when it has no title.
    public var displayTitle: String {
        title ?? id
    }

    /// The `schedule` key: when the schedule fires. The key holds a direct
    /// form of ``AgentScheduleSpec``: a five-field cron text, an ISO 8601
    /// time, or `every N unit`.
    public let schedule: AgentScheduleSpec

    /// The `scheduleText` key: the English text that a model read into
    /// ``schedule``, or `nil`.
    public let scheduleText: String?

    /// The `timeZone` key: the time zone that the schedule fires in. The
    /// current time zone when the key is absent.
    public let timeZone: TimeZone

    /// The `agent` key: the id of the agent of each firing.
    /// ``AgentCatalog/defaultAgentID`` when the key is absent or holds no
    /// text.
    public let agent: String

    /// The `until` key: the time after which the schedule does not fire, or
    /// `nil` for no end.
    public let until: Date?

    /// The `count` key: the most firings of the schedule, or `nil` for no
    /// count.
    public let count: Int?

    /// `true` when the schedule is on. `false` when the `enabled` key is
    /// `false`, or is not `true` or `false`.
    public let isEnabled: Bool

    /// The `tags` key: the tags of the schedule. Empty when the key is
    /// absent.
    public let tags: [String]

    /// The `folder` key: the folder that a firing of a schedule of the user
    /// layer starts in, or `nil`. A schedule of a project layer starts in
    /// its project folder, thus it has no folder here.
    public let folder: URL?

    /// The `machine` key: the id of the one Mac that fires the schedule, or
    /// `nil` when the key is absent or holds no text. The value is an opaque
    /// id that the host gives: a hash of the hardware id of the Mac. It is
    /// never a computer name or a plain hardware id, because a schedule of a
    /// project layer can go into git. The computer name is a display name
    /// only.
    public let machine: String?

    /// The `machineName` key: the display name of the Mac of ``machine``
    /// when the schedule moved there, or `nil` when the key is absent or
    /// holds no text. It is a display name only: the scheduler reads
    /// ``machine``, and no rule reads this value but that it is text.
    public let machineName: String?

    /// The `notify` key: the session that also gets the result of each
    /// firing as mail, or `nil`.
    public let notify: ULID?

    /// The body of the file: the prompt of each firing.
    public let prompt: String

    /// The layer that gave the file: the user layer or a project layer.
    public let layer: AgentWriteLayer

    /// The file of the schedule: the layer position, the layer root, and the
    /// URL.
    public let provenance: ScheduleDiagnostic.Provenance

    /// The URL of the schedule document:
    /// `<layer root>/schedules/<id>/SCHEDULE.md`.
    public var url: URL {
        provenance.url
    }

    /// Makes a schedule from one located document, and applies the rules.
    ///
    /// A folder name that is not a valid id, a missing document, a
    /// frontmatter that did not decode, and each value that does not read
    /// give a `skip` and `nil`. An unknown key, a `folder` of a project
    /// layer, and `enabled: false` give an advisory, and a value of `enabled`
    /// that is not `true` or `false` gives a warning. With those, the schedule
    /// loads.
    ///
    /// - Parameters:
    ///   - id: The name of the schedule folder.
    ///   - document: The document of the winning copy, or `nil`.
    ///   - layer: The layer of the file.
    ///   - provenance: The file of the schedule.
    ///   - diagnostics: The list that receives the diagnostics of the file.
    init?(
        id: String,
        document: Located<FrontmatterDocument<ScheduleFrontmatter>>?,
        layer: AgentWriteLayer,
        provenance: ScheduleDiagnostic.Provenance,
        diagnostics: inout [ScheduleDiagnostic]
    ) {
        guard AgentDefinitionRules.isValidID(id) else {
            diagnostics.append(ScheduleDefinitionRules.invalidIDFinding(id).diagnostic(schedule: nil, provenance: provenance))
            return nil
        }
        guard let document, let frontmatter = document.value.metadata else {
            diagnostics.append(ScheduleDefinitionRules.noFrontmatterFinding.diagnostic(schedule: id, provenance: provenance))
            return nil
        }
        var rules = ScheduleDefinitionRules(frontmatter: frontmatter, layer: layer)
        let checked = rules.check(body: document.value.content)
        diagnostics += rules.findings.map { finding in finding.diagnostic(schedule: id, provenance: provenance) }
        guard let checked else {
            return nil
        }
        self.id = id
        self.title = ScheduleDefinitionRules.given(frontmatter.title)
        self.schedule = checked.schedule
        self.scheduleText = ScheduleDefinitionRules.given(frontmatter.scheduleText)
        self.timeZone = checked.timeZone
        self.agent = checked.agent
        self.until = checked.until
        self.count = checked.count
        self.isEnabled = frontmatter.enablement.isEnabled
        self.tags = frontmatter.tags ?? []
        self.folder = checked.folder
        self.machine = checked.machine
        self.machineName = ScheduleDefinitionRules.given(frontmatter.machineName)
        self.notify = checked.notify
        self.prompt = checked.prompt
        self.layer = layer
        self.provenance = provenance
    }
}
