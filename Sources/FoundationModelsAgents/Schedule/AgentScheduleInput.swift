import Foundation
import ULID

// The one check of the input of a schedule. `schedule agent` and
// `edit schedule` of the `agents` tool, and `addSchedule` and `updateSchedule`
// of the `agents` endpoint, read their fields here.

/// The fields of a schedule as a model or a client wrote them. A field that
/// is `nil` was not given.
struct AgentScheduleFields: Sendable {
    /// The schedule text: a direct form, or English.
    var schedule: String?

    /// The task prompt of each firing.
    var prompt: String?

    /// The name of the agent. Blank text is not given.
    var agent: String?

    /// The end of a recurring task as a date and time. Blank text is not
    /// given.
    var until: String?

    /// The most firings of a recurring task.
    var count: Int?

    /// The name of the task. Blank text is not given.
    var title: String?

    /// The IANA name of the time zone. Blank text is not given.
    var timeZone: String?

    /// `true` to resume the task, `false` to pause it.
    var enabled: Bool?
}

/// The checked changes of one task. A part that is `nil` does not change.
struct AgentScheduleEdit: Sendable {
    /// A schedule that was read.
    struct Timing: Sendable {
        /// When the task fires.
        let spec: AgentScheduleSpec

        /// The English text that the normalizer read, or `nil` for a direct
        /// form.
        let english: String?
    }

    /// The new schedule.
    var timing: Timing?

    /// The new prompt.
    var prompt: String?

    /// The id of the new agent.
    var agent: String?

    /// The new end.
    var until: Date?

    /// The new count of firings.
    var count: Int?

    /// The new name.
    var title: String?

    /// The new time zone.
    var timeZone: TimeZone?

    /// `true` to resume the task, `false` to pause it.
    var enabled: Bool?
}

/// A schedule input that is refused.
struct AgentScheduleInputError: Error, Equatable {
    /// What is wrong, and how to correct it.
    let message: String
}

extension AgentsToolContext {
    /// Checks the fields of a new task of `owner`.
    ///
    /// - Parameters:
    ///   - fields: The fields. An absent agent is the default agent, and an
    ///     absent time zone is the local time zone.
    ///   - owner: The session that owns the task, or `nil` for the host.
    /// - Returns: The request of the task, which works in the folder of the
    ///   run of this context.
    /// - Throws: ``AgentScheduleInputError`` for the first field that is not
    ///   valid.
    func scheduleRequest(
        from fields: AgentScheduleFields, owner: ULID?
    ) async throws(AgentScheduleInputError) -> AgentScheduleRequest {
        var given = fields
        given.prompt = fields.prompt ?? ""
        given.schedule = fields.schedule ?? ""
        given.agent = Self.givenText(fields.agent) ?? AgentCatalog.defaultAgentID
        let edit = try await scheduleEdit(from: given, timeZone: .current)
        guard let timing = edit.timing, let prompt = edit.prompt, let agent = edit.agent else {
            throw AgentScheduleInputError(message: AgentScheduleReader.directForms)
        }
        return AgentScheduleRequest(
            agent: agent, prompt: prompt, spec: timing.spec, english: timing.english,
            timeZone: edit.timeZone ?? .current, until: edit.until, count: edit.count, name: edit.title, owner: owner,
            workingDirectory: parent?.workingDirectory)
    }

    /// Checks the given fields of a change of `task`.
    ///
    /// - Parameters:
    ///   - fields: The fields. A field that is `nil` does not change.
    ///   - task: The task.
    /// - Returns: The checked changes.
    /// - Throws: ``AgentScheduleInputError`` for an ended task, or for the
    ///   first field that is not valid.
    func scheduleEdit(
        from fields: AgentScheduleFields, of task: AgentScheduledTask
    ) async throws(AgentScheduleInputError) -> AgentScheduleEdit {
        guard task.state != .ended else {
            throw AgentScheduleInputError(message: AgentsToolScheduleText.endedSchedule(task))
        }
        return try await scheduleEdit(from: fields, timeZone: task.timeZone)
    }

    /// Checks each given field, in this order: the prompt, the agent, the
    /// count, the time zone, the end and the schedule.
    ///
    /// The agent must be one that `start agent` of this context can start, or
    /// the default agent (``scheduleCorrective(forAgent:)``). A schedule text
    /// in English goes to the flash slot of the profile; an ambiguous text is
    /// refused, not guessed.
    ///
    /// - Parameters:
    ///   - fields: The fields.
    ///   - defaultZone: The time zone when the fields give none.
    /// - Returns: The checked changes.
    /// - Throws: ``AgentScheduleInputError`` for the first field that is not
    ///   valid.
    private func scheduleEdit(
        from fields: AgentScheduleFields, timeZone defaultZone: TimeZone
    ) async throws(AgentScheduleInputError) -> AgentScheduleEdit {
        if let prompt = fields.prompt, !AgentDefinitionRules.holdsText(prompt) {
            throw AgentScheduleInputError(message: AgentsToolText.blankPrompt)
        }
        let agent = Self.givenText(fields.agent)
        if let corrective = agent.flatMap(scheduleCorrective(forAgent:)) {
            throw AgentScheduleInputError(message: corrective)
        }
        if let count = fields.count, count < 1 {
            throw AgentScheduleInputError(message: AgentsToolScheduleText.countBelowOne)
        }
        let givenZone = try Self.timeZone(from: fields.timeZone)
        let zone = givenZone ?? defaultZone
        let now = runner.scheduler.clock.now
        let until = try Self.end(from: fields.until, timeZone: zone, now: now)
        var timing: AgentScheduleEdit.Timing?
        if let schedule = fields.schedule {
            timing = try await readTiming(schedule, timeZone: zone, now: now)
        }
        return AgentScheduleEdit(
            timing: timing, prompt: fields.prompt, agent: agent, until: until, count: fields.count,
            title: Self.givenText(fields.title)?.trimmingCharacters(in: .whitespacesAndNewlines), timeZone: givenZone, enabled: fields.enabled)
    }

    /// Reads a schedule text.
    ///
    /// - Parameters:
    ///   - text: The text.
    ///   - timeZone: The time zone of the task.
    ///   - now: The current time.
    /// - Returns: The schedule.
    /// - Throws: ``AgentScheduleInputError`` with the correction of the
    ///   reader.
    private func readTiming(
        _ text: String, timeZone: TimeZone, now: Date
    ) async throws(AgentScheduleInputError) -> AgentScheduleEdit.Timing {
        let reader = AgentScheduleReader(
            normalizer: runner.environment.selectionModel.map { ModelScheduleNormalizer(model: $0) })
        switch await reader.read(text, timeZone: timeZone, now: now) {
        case .parsed(let spec, let english):
            return AgentScheduleEdit.Timing(spec: spec, english: english)
        case .refused(let reason):
            throw AgentScheduleInputError(message: reason)
        }
    }

    /// Gives a text that holds more than white space.
    ///
    /// - Parameter text: The text of a field, or `nil`.
    /// - Returns: The text, or `nil` when it is blank.
    private static func givenText(_ text: String?) -> String? {
        text.flatMap { AgentDefinitionRules.holdsText($0) ? $0 : nil }
    }

    /// Reads a time zone.
    ///
    /// - Parameter text: The IANA name, or `nil`.
    /// - Returns: The time zone, or `nil` when none is given.
    /// - Throws: ``AgentScheduleInputError`` for a name that is not known.
    private static func timeZone(from text: String?) throws(AgentScheduleInputError) -> TimeZone? {
        guard let text = givenText(text) else { return nil }
        guard let zone = TimeZone(identifier: text.trimmingCharacters(in: .whitespaces)) else {
            throw AgentScheduleInputError(message: AgentsToolScheduleText.unknownTimeZone(text))
        }
        return zone
    }

    /// Reads the end of a task.
    ///
    /// - Parameters:
    ///   - text: The date and time, or `nil`.
    ///   - timeZone: The time zone of a time with no zone.
    ///   - now: The current time.
    /// - Returns: The end, or `nil` when none is given.
    /// - Throws: ``AgentScheduleInputError`` for a text that is not a date and
    ///   time, or that is not later than `now`.
    private static func end(
        from text: String?, timeZone: TimeZone, now: Date
    ) throws(AgentScheduleInputError) -> Date? {
        guard let text = givenText(text) else { return nil }
        guard let date = AgentScheduleSpec.parseDate(text.trimmingCharacters(in: .whitespaces), timeZone: timeZone)
        else {
            throw AgentScheduleInputError(message: AgentsToolScheduleText.badUntil(text))
        }
        guard date > now else {
            throw AgentScheduleInputError(message: AgentsToolScheduleText.pastUntil(text))
        }
        return date
    }
}

// MARK: - The edit of a task

extension AgentScheduledTask {
    /// Changes the given parts of a task that has not ended.
    ///
    /// Only the given parts change. The next firing is found again after a
    /// change of the schedule or of the time zone. A made name follows the
    /// agent and the schedule. A one-time schedule has no end and no count. A
    /// recurring schedule with no end and no count ends after
    /// ``defaultLifetime``, as a new one does.
    ///
    /// - Parameters:
    ///   - edit: The changes.
    ///   - now: The current time.
    mutating func apply(_ edit: AgentScheduleEdit, now: Date) {
        guard state != .ended else { return }
        let hasMadeName = name == madeName
        agent = edit.agent ?? agent
        prompt = edit.prompt ?? prompt
        timeZoneIdentifier = edit.timeZone?.identifier ?? timeZoneIdentifier
        if let timing = edit.timing {
            spec = timing.spec
            english = timing.english
        }
        name = edit.title ?? (hasMadeName ? madeName : name)
        setLimits(until: edit.until ?? end, count: edit.count ?? maxRuns, now: now)
        if edit.timing != nil || edit.timeZone != nil {
            nextFiring = spec.next(after: now, anchor: created, timeZone: timeZone)
        }
        apply(isEnabled: edit.enabled, now: now)
        endIfDone(at: now)
    }

    /// Pauses an active task, or resumes a paused task. The next firing of a
    /// resumed task is the first one after `now`: the firings of the pause do
    /// not run.
    ///
    /// - Parameters:
    ///   - isEnabled: `true` to resume, `false` to pause, `nil` for no change.
    ///   - now: The current time.
    private mutating func apply(isEnabled: Bool?, now: Date) {
        switch (isEnabled, state) {
        case (false, .active):
            state = .paused
        case (true, .paused):
            state = .active
            advance(after: now)
        default:
            break
        }
    }
}
