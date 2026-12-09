import Foundation
import FoundationModelsExtras
import ULID

/// One finding of the schedule rules before it gets a file: a code, a
/// severity and a message.
struct ScheduleFinding: Sendable, Equatable {
    /// What the finding is about.
    let code: ScheduleDiagnostic.Code

    /// How serious the finding is.
    let severity: ScheduleDiagnostic.Severity

    /// The text of the finding.
    let message: String

    /// Makes the diagnostic of this finding for one file.
    ///
    /// - Parameters:
    ///   - schedule: The id of the schedule, or `nil` when it is not known.
    ///   - provenance: The file that the finding is about.
    /// - Returns: The diagnostic.
    func diagnostic(schedule: String?, provenance: ScheduleDiagnostic.Provenance) -> ScheduleDiagnostic {
        ScheduleDiagnostic(code: code, severity: severity, schedule: schedule, provenance: provenance, message: message)
    }

    /// Makes a skip: the schedule does not load.
    ///
    /// - Parameters:
    ///   - code: What the finding is about.
    ///   - reason: What is wrong. The message adds that the schedule does not
    ///     load.
    /// - Returns: The finding.
    static func skip(_ code: ScheduleDiagnostic.Code, _ reason: String) -> ScheduleFinding {
        ScheduleFinding(code: code, severity: .skip, message: "\(reason); the schedule does not load")
    }
}

/// The values of one schedule file that the rules checked.
struct CheckedSchedule: Sendable {
    /// When the schedule fires.
    let schedule: AgentScheduleSpec

    /// The time zone of the schedule.
    let timeZone: TimeZone

    /// The id of the agent of each firing.
    let agent: String

    /// The end of the schedule, or `nil`.
    let until: Date?

    /// The most firings, or `nil`.
    let count: Int?

    /// The folder of a firing, or `nil`.
    let folder: URL?

    /// The id of the one Mac that fires the schedule, or `nil`.
    let machine: String?

    /// The session to notify, or `nil`.
    let notify: ULID?

    /// The prompt of each firing.
    let prompt: String
}

/// The rules of one schedule file.
///
/// Each value of the wrong type, and each value that does not read, is a
/// `skip`: a schedule fires with no person to watch it, thus a schedule with a
/// value that does not read does not load. An unknown key and a `folder` of a
/// project layer are advisories. The `enabled` key follows the rule of the
/// agents: `false` is an advisory, and a value that is not `true` or `false`
/// is a warning that turns the schedule off.
struct ScheduleDefinitionRules {
    /// The time of `parse` of a schedule text. A file has no clock, thus a
    /// one-time schedule in the past still reads. The scheduler decides
    /// whether such a schedule has ended.
    static let readTime = Date.distantPast

    /// The character that starts an absolute path.
    private static let pathRoot = "/"

    /// The one word that means "this Mac" in the `machine` field of the
    /// `schedules` tool. The tool writes the id of this Mac in its place, thus
    /// a file never holds the word.
    static let thisMachineWord = "this"

    /// The findings of the rules, in order.
    private(set) var findings: [ScheduleFinding] = []

    /// The frontmatter of the file.
    private let frontmatter: ScheduleFrontmatter

    /// The layer of the file.
    private let layer: AgentWriteLayer

    /// Makes the rules of one file.
    ///
    /// - Parameters:
    ///   - frontmatter: The decoded frontmatter.
    ///   - layer: The layer of the file.
    init(frontmatter: ScheduleFrontmatter, layer: AgentWriteLayer) {
        self.frontmatter = frontmatter
        self.layer = layer
    }

    /// The skip for a schedule folder name that is not a valid id. The rule
    /// is the id rule of an agent folder name.
    ///
    /// - Parameter id: The name of the schedule folder.
    /// - Returns: The finding.
    static func invalidIDFinding(_ id: String) -> ScheduleFinding {
        ScheduleFinding(code: .invalidID, severity: .skip, message: AgentDefinitionRules.invalidIDFinding(id).message)
    }

    /// The skip for a file with no frontmatter block, or with a frontmatter
    /// that did not decode.
    static let noFrontmatterFinding = ScheduleFinding(
        code: .noFrontmatter, severity: .skip, message: AgentDefinitionRules.noFrontmatterFinding.message)

    /// Gives the text of a value that holds more than white space.
    ///
    /// - Parameter text: The value of a key, or `nil`.
    /// - Returns: The trimmed text, or `nil` when it is blank.
    static func given(_ text: String?) -> String? {
        text.flatMap { AgentDefinitionRules.holdsText($0) ? $0.trimmingCharacters(in: .whitespacesAndNewlines) : nil }
    }

    /// Applies each rule to the frontmatter and to the body.
    ///
    /// - Parameter body: The body of the file: the prompt.
    /// - Returns: The checked values, or `nil` when a rule gave a skip.
    mutating func check(body: String) -> CheckedSchedule? {
        findings = wrongTypeFindings()
        let zone = timeZone()
        var schedule: AgentScheduleSpec?
        var until: Date?
        if let zone {
            schedule = self.schedule(in: zone)
            until = self.until(in: zone)
        }
        let count = count()
        let agent = agent()
        let folder = folder()
        let machine = machine()
        let notify = notify()
        let prompt = prompt(of: body)
        findings += noteFindings() + unknownKeyFindings() + enabledFindings()
        guard !findings.contains(where: { $0.severity == .skip }), let zone, let schedule, let agent, let prompt
        else {
            return nil
        }
        return CheckedSchedule(
            schedule: schedule, timeZone: zone, agent: agent, until: until, count: count, folder: folder,
            machine: machine, notify: notify, prompt: prompt)
    }

    /// The wrong type rule: each key whose value has the wrong type is a
    /// skip.
    ///
    /// - Returns: The findings, in sorted key order.
    private func wrongTypeFindings() -> [ScheduleFinding] {
        frontmatter.wrongTypeFields.sorted { $0.key < $1.key }.compactMap { key, value in
            ScheduleFrontmatterField.byKey[key].map { field in
                ScheduleFinding.skip(
                    .wrongType, "the value '\(value.flowText)' of '\(key)' is not \(field.kind.rawValue)")
            }
        }
    }

    /// Records `finding`, and gives no value.
    ///
    /// - Parameter finding: The finding.
    /// - Returns: `nil`.
    private mutating func refuse<Value>(_ finding: ScheduleFinding) -> Value? {
        findings.append(finding)
        return nil
    }

    /// The `timeZone` rule: the value must name a known IANA time zone.
    ///
    /// - Returns: The time zone, the current time zone when the key is
    ///   absent, or `nil` for a value that does not read.
    private mutating func timeZone() -> TimeZone? {
        guard let text = Self.given(frontmatter.timeZone) else {
            return .current
        }
        return TimeZone(identifier: text)
            ?? refuse(.skip(.invalidValue, "the 'timeZone' value '\(text)' is not a known IANA time zone"))
    }

    /// The `schedule` rule: the key is required, and its value must be a
    /// direct form of `AgentScheduleSpec`.
    ///
    /// - Parameter timeZone: The time zone of the schedule.
    /// - Returns: The schedule, or `nil` when the key is absent or its value
    ///   does not read.
    private mutating func schedule(in timeZone: TimeZone) -> AgentScheduleSpec? {
        guard let text = Self.given(frontmatter.schedule) else {
            let isWrongType = frontmatter.wrongTypeFields[ScheduleFrontmatterField.scheduleKey] != nil
            return isWrongType ? nil : refuse(.skip(.missingSchedule, "the frontmatter has no 'schedule'"))
        }
        switch AgentScheduleSpec.parse(text, timeZone: timeZone, now: Self.readTime) {
        case .parsed(let spec):
            return spec
        case .refused(let reason):
            return refuse(.skip(.invalidSchedule, "the 'schedule' value '\(text)' is refused: \(reason)"))
        case .notDirect:
            return refuse(
                .skip(
                    .invalidSchedule,
                    "the 'schedule' value '\(text)' is not a cron text, an ISO 8601 time, or 'every N unit'; "
                        + "the English text goes in 'scheduleText', and its direct form in 'schedule'"))
        }
    }

    /// The `until` rule: the value must be an ISO 8601 date and time. A time
    /// with no zone is read in the time zone of the schedule.
    ///
    /// - Parameter timeZone: The time zone of the schedule.
    /// - Returns: The end, or `nil` when the key is absent or its value does
    ///   not read.
    private mutating func until(in timeZone: TimeZone) -> Date? {
        guard let text = Self.given(frontmatter.until) else {
            return nil
        }
        return AgentScheduleSpec.parseDate(text, timeZone: timeZone)
            ?? refuse(
                .skip(
                    .invalidValue,
                    "the 'until' value '\(text)' is not an ISO 8601 date and time" + Self.untilExample(for: text)))
    }

    /// The time of day that the example of a date with no time adds: the
    /// start of the day in UTC.
    private static let startOfDayUTC = "T00:00:00Z"

    /// Gives a correct example of a date and time of the same day, for an
    /// `until` value that is a date with no time, for example `2027-01-01`.
    ///
    /// - Parameter text: The `until` value.
    /// - Returns: The text after the message, or an empty text when the
    ///   value is not a date with no time.
    private static func untilExample(for text: String) -> String {
        guard text.wholeMatch(of: #/\d{4}-\d{2}-\d{2}/#) != nil else {
            return ""
        }
        return "; a date needs a time, for example '\(text)\(startOfDayUTC)'"
    }

    /// The `count` rule: the value must be 1 or more.
    ///
    /// - Returns: The count, or `nil` when the key is absent or its value is
    ///   below 1.
    private mutating func count() -> Int? {
        guard let count = frontmatter.count else {
            return nil
        }
        return count >= 1 ? count : refuse(.skip(.invalidValue, "the 'count' value \(count) is below 1"))
    }

    /// The `agent` rule: the value must be a valid agent id. A blank value is
    /// the default agent.
    ///
    /// - Returns: The id of the agent, or `nil` for a value that does not
    ///   read.
    private mutating func agent() -> String? {
        guard let text = Self.given(frontmatter.agent) else {
            return AgentCatalog.defaultAgentID
        }
        return AgentDefinitionRules.isValidID(text)
            ? text : refuse(.skip(.invalidValue, "the 'agent' value '\(text)' is not \(AgentDefinitionRules.idRule)"))
    }

    /// The `folder` rule: a schedule of a project layer starts in its project
    /// folder, thus its `folder` is an advisory. For the user layer, the
    /// value must be an absolute path, or a path that starts with `~`.
    ///
    /// - Returns: The folder, or `nil` when the key is absent, when it is
    ///   ignored, or when its value does not read.
    private mutating func folder() -> URL? {
        guard let text = Self.given(frontmatter.folder) else {
            return nil
        }
        guard layer == .user else {
            findings.append(
                ScheduleFinding(
                    code: .ignoredFolder, severity: .advisory,
                    message: "the 'folder' key is ignored: a schedule of a project layer starts in its project folder"))
            return nil
        }
        let path = NSString(string: text).expandingTildeInPath
        return path.hasPrefix(Self.pathRoot)
            ? URL(filePath: path, directoryHint: .isDirectory)
            : refuse(.skip(.invalidValue, "the 'folder' value '\(text)' is not an absolute path"))
    }

    /// The `machine` rule: the value is the opaque id of a Mac. The word
    /// ``thisMachineWord`` is the word of the `schedules` tool, not an id: a
    /// hand-written `machine: this` is a skip that tells to use the edit of
    /// the tool, which writes the id of this Mac.
    ///
    /// - Returns: The id, or `nil` when the key is absent or its value is the
    ///   word of the tool.
    private mutating func machine() -> String? {
        guard let text = Self.given(frontmatter.machine) else {
            return nil
        }
        guard text.lowercased() != Self.thisMachineWord else {
            return refuse(
                .skip(
                    .invalidValue,
                    "the 'machine' value '\(text)' is the word of the schedules tool, not the id of a Mac; to fire "
                        + "the schedule on this Mac, use update with this id and machine: \"\(Self.thisMachineWord)\" "
                        + "in the group `\(GroupCorrection.schedules)`, through the `\(GroupCorrection.graphQLToolName)` "
                        + "tool, which writes the id of this Mac"))
        }
        return text
    }

    /// The `notify` rule: the value must be a session id.
    ///
    /// - Returns: The session, or `nil` when the key is absent or its value
    ///   does not read.
    private mutating func notify() -> ULID? {
        guard let text = Self.given(frontmatter.notify) else {
            return nil
        }
        return ULID(writtenAs: text) ?? refuse(.skip(.invalidValue, "the 'notify' value '\(text)' is not a session id"))
    }

    /// The prompt rule: the body must hold text.
    ///
    /// - Parameter body: The body of the file.
    /// - Returns: The body, or `nil` when it holds no text.
    private mutating func prompt(of body: String) -> String? {
        AgentDefinitionRules.holdsText(body) ? body : refuse(.skip(.missingPrompt, "the body holds no prompt"))
    }

    /// The decode note rule: each decode note is an advisory.
    ///
    /// - Returns: The findings, in the order of the notes.
    private func noteFindings() -> [ScheduleFinding] {
        frontmatter.notes.map { note in ScheduleFinding(code: .decodeNote, severity: .advisory, message: note) }
    }

    /// The unknown key rule: each unknown key is an advisory.
    ///
    /// - Returns: The findings, in sorted key order.
    private func unknownKeyFindings() -> [ScheduleFinding] {
        frontmatter.unknownFields.keys.sorted().map { key in
            ScheduleFinding(code: .unknownKey, severity: .advisory, message: "the key '\(key)' is not known; the key is ignored")
        }
    }

    /// The `enabled` rule: `false` is an advisory, because the schedule is in
    /// the catalog as the file asks. A value that is not `true` or `false` is
    /// a warning, because it also turns the schedule off.
    ///
    /// - Returns: The findings.
    private func enabledFindings() -> [ScheduleFinding] {
        switch frontmatter.enablement {
        case .enabled:
            []
        case .disabled:
            [ScheduleFinding(
                code: .disabledSchedule, severity: .advisory,
                message: "the schedule is turned off ('\(FrontmatterEnablement.key): false')")]
        case .invalid(let message):
            [ScheduleFinding(code: .invalidEnabled, severity: .warning, message: message)]
        }
    }
}
