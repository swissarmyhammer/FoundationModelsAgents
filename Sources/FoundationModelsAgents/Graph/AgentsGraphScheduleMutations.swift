import FoundationModelsExtras
import ULID

// The schedule mutations of the `agents` endpoint (D251): `addSchedule`,
// `updateSchedule` and `removeSchedule`. The check of each input is the check
// of `schedule agent` and `edit schedule` of the `agents` tool
// (`AgentScheduleInput.swift`). Each write goes to the scheduler of the runner
// that holds the schedule, thus `scheduleChanges` gives one change for it.

// MARK: - Inputs and payloads

/// The `input` object of `addSchedule`.
struct AddScheduleInput: Codable, Sendable {
    /// The session that owns the schedule and gets the result of each firing.
    let sessionId: ToolkitID

    /// The schedule text.
    let schedule: String

    /// The task prompt of each firing.
    let prompt: String

    /// The id of the agent, or `nil` for the default agent.
    let agent: ToolkitID?

    /// The end of a recurring schedule, or `nil`.
    let until: DateTime?

    /// The most firings of a recurring schedule, or `nil`.
    let count: Int?

    /// The name to show, or `nil` for a made name.
    let title: String?

    /// The IANA time zone, or `nil` for the local time zone.
    let timeZone: String?

    /// The fields that the shared check reads.
    var fields: AgentScheduleFields {
        AgentScheduleFields(
            schedule: schedule, prompt: prompt, agent: agent?.text, until: until?.rfc3339, count: count, title: title,
            timeZone: timeZone)
    }
}

/// The `input` object of `updateSchedule`. A field that is `nil` does not
/// change.
struct UpdateScheduleInput: Codable, Sendable {
    /// The id of the schedule to change.
    let id: ToolkitID

    /// The new schedule text, or `nil`.
    let schedule: String?

    /// The new task prompt of each firing, or `nil`.
    let prompt: String?

    /// The id of the new agent, or `nil`.
    let agent: ToolkitID?

    /// The new end of a recurring schedule, or `nil`.
    let until: DateTime?

    /// The new count of firings of a recurring schedule, or `nil`.
    let count: Int?

    /// The new name to show, or `nil`.
    let title: String?

    /// The new IANA time zone, or `nil`.
    let timeZone: String?

    /// `true` to resume the schedule, `false` to pause it, or `nil`.
    let enabled: Bool?

    /// The fields that the shared check reads.
    var fields: AgentScheduleFields {
        AgentScheduleFields(
            schedule: schedule, prompt: prompt, agent: agent?.text, until: until?.rfc3339, count: count, title: title,
            timeZone: timeZone, enabled: enabled)
    }
}

/// The `input` object of `removeSchedule`.
struct RemoveScheduleInput: Codable, Sendable {
    /// The id of the schedule to end.
    let id: ToolkitID
}

/// The `RemoveSchedulePayload` object: what `removeSchedule` ended.
struct RemoveSchedulePayload: Sendable {
    /// The id of the ended schedule.
    let id: ToolkitID

    /// The ended schedule, or `nil` when its session closed at the same time.
    let schedule: AgentsGraphSchedule?
}

// MARK: - Errors

/// The errors of the schedule mutations of the `agents` endpoint. An id that
/// no schedule or no session has gives the `NOT_FOUND` of the toolkit, and an
/// external client gets its `EXTERNAL_CLIENT_READ_ONLY`.
enum AgentsGraphScheduleError: CodedError, Equatable {
    /// `INVALID_SCHEDULE`: a field of the schedule is not valid, or the
    /// schedule ended. The message tells why.
    case invalidSchedule(message: String)

    /// The code of ``invalidSchedule(message:)``.
    private static let invalidScheduleCode = "INVALID_SCHEDULE"

    /// Each code of this type, for rule 8 of EXTRAS-9.
    static let codes = [invalidScheduleCode]

    /// The code of the error.
    var code: String {
        switch self {
        case .invalidSchedule: Self.invalidScheduleCode
        }
    }

    /// The message of the error: what is wrong, and how to correct the call.
    var message: String {
        switch self {
        case .invalidSchedule(let message): message
        }
    }
}

// MARK: - Resolvers

extension AgentsGraphResolver {
    /// The kind of the id of a schedule in a `NOT_FOUND` error.
    private static let scheduleKind = "schedule"

    /// The kind of the id of a session in a `NOT_FOUND` error.
    private static let sessionKind = "session"

    /// Resolves `Mutation.addSchedule`: schedules an agent for a session.
    ///
    /// The only runner of a registry accepts each valid session id. With
    /// several runners, the runner that knows the session gets the schedule
    /// (``AgentScheduleDirectory/runner(ofSession:)``).
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The new schedule.
    /// - Returns: The schedule.
    /// - Throws: `EXTERNAL_CLIENT_READ_ONLY` for an external client,
    ///   `NOT_FOUND` for an id that is not valid and when no one of several
    ///   runners knows the session, or `INVALID_SCHEDULE`.
    func addSchedule(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<AddScheduleInput>
    ) async throws -> AgentsGraphSchedule? {
        try Self.requireScheduleWriter(context)
        let input = arguments.input
        guard let session = ULID(writtenAs: input.sessionId.text),
            let runner = await directory.runner(ofSession: session)
        else {
            throw GraphQLToolkitError.notFound(kind: Self.sessionKind, id: input.sessionId.text)
        }
        let scheduleContext = await runner.scheduleContext(ofSession: session)
        do {
            let request = try await scheduleContext.scheduleRequest(from: input.fields, owner: session)
            return AgentsGraphSchedule(await runner.schedule(request))
        } catch {
            throw AgentsGraphScheduleError.invalidSchedule(message: error.message)
        }
    }

    /// Resolves `Mutation.updateSchedule`: changes the given fields of a
    /// schedule, as one change. `enabled` pauses and resumes it.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The schedule and the changes.
    /// - Returns: The changed schedule.
    /// - Throws: `EXTERNAL_CLIENT_READ_ONLY` for an external client,
    ///   `NOT_FOUND` when no schedule has the id, or `INVALID_SCHEDULE` for
    ///   an ended schedule or a field that is not valid.
    func updateSchedule(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<UpdateScheduleInput>
    ) async throws -> AgentsGraphSchedule? {
        try Self.requireScheduleWriter(context)
        let input = arguments.input
        let (runner, task) = try await holder(ofSchedule: input.id)
        let scheduleContext = await runner.scheduleContext(ofSession: task.owner)
        let edit: AgentScheduleEdit
        do {
            edit = try await scheduleContext.scheduleEdit(from: input.fields, of: task)
        } catch {
            throw AgentsGraphScheduleError.invalidSchedule(message: error.message)
        }
        guard let edited = await runner.scheduler.edit(id: task.id, with: edit) else {
            throw GraphQLToolkitError.notFound(kind: Self.scheduleKind, id: input.id.text)
        }
        return AgentsGraphSchedule(edited)
    }

    /// Resolves `Mutation.removeSchedule`: ends a schedule, as
    /// `cancel schedule` of the `agents` tool does. A firing that runs goes
    /// on.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The schedule.
    /// - Returns: The id, and the ended schedule.
    /// - Throws: `EXTERNAL_CLIENT_READ_ONLY` for an external client, or
    ///   `NOT_FOUND` when no schedule has the id.
    func removeSchedule(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<RemoveScheduleInput>
    ) async throws -> RemoveSchedulePayload? {
        try Self.requireScheduleWriter(context)
        let (runner, task) = try await holder(ofSchedule: arguments.input.id)
        let ended = await runner.cancelSchedule(id: task.id)
        return RemoveSchedulePayload(
            id: ToolkitID(task.id.description), schedule: ended.map(AgentsGraphSchedule.init))
    }

    // MARK: - Support

    /// Refuses a client that cannot change a schedule.
    ///
    /// - Parameter context: The context of the call.
    /// - Throws: `EXTERNAL_CLIENT_READ_ONLY` for an external client.
    ///   ``AgentsGraphError/catalogNotLoaded`` before the first load: the
    ///   agent of a schedule cannot be checked then.
    private static func requireScheduleWriter(_ context: AgentsGraphContext) throws {
        if context.viewer?.trust == .external {
            throw GraphQLToolkitError.externalClientReadOnly
        }
        _ = try context.loadedCatalog()
    }

    /// Finds a schedule and the runner that holds it.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The runner and the task.
    /// - Throws: `NOT_FOUND` when no schedule has the id.
    private func holder(ofSchedule id: ToolkitID) async throws -> (runner: AgentRunner, task: AgentScheduledTask) {
        guard let taskID = ULID(writtenAs: id.text), let holder = await directory.holder(ofTask: taskID) else {
            throw GraphQLToolkitError.notFound(kind: Self.scheduleKind, id: id.text)
        }
        return holder
    }
}
