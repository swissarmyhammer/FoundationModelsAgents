import FoundationModelsExtras
import Graphiti
import ULID

// The schedules of the `agents` endpoint (D251): the types that the resolvers
// give, and the resolvers of the reads. Each resolver reads
// `AgentScheduleDirectory`, the schedules of each runner of the registry. The
// `list schedules` and `show schedule` operations of the `agents` tool read
// the same tasks.

// MARK: - Types

/// The state of a schedule, as the `agents` endpoint names it.
enum AgentsGraphScheduleState: String, Codable, CaseIterable, Sendable {
    /// The schedule fires.
    case active = "ACTIVE"

    /// The schedule does not fire until it is enabled.
    case paused = "PAUSED"

    /// The schedule does not fire again.
    case ended = "ENDED"

    /// Gives the GraphQL name of the state of a task.
    ///
    /// - Parameter state: The state of the task.
    init(_ state: AgentScheduledTask.State) {
        switch state {
        case .active: self = .active
        case .paused: self = .paused
        case .ended: self = .ended
        }
    }
}

/// The `Schedule` object: one scheduled agent.
///
/// A field that `schedule agent` takes as a parameter has the name of that
/// parameter.
struct AgentsGraphSchedule: Sendable {
    /// The id of the schedule.
    let id: ToolkitID

    /// The session that owns the schedule and gets the result of each firing,
    /// or `nil` for the host.
    let sessionId: ToolkitID?

    /// The name to show.
    let title: String

    /// The id of the agent of each firing.
    let agent: ToolkitID

    /// The task prompt of each firing.
    let prompt: String

    /// The normalized schedule text.
    let schedule: String

    /// The identifier of the time zone of the schedule.
    let timeZone: String

    /// The time after which the schedule does not fire, or `nil`.
    let until: DateTime?

    /// The most firings, or `nil`.
    let count: Int?

    /// `true` when the schedule fires: its state is `ACTIVE`.
    let enabled: Bool

    /// The state of the schedule.
    let state: AgentsGraphScheduleState

    /// Why the schedule ended, or `nil` while it has not ended.
    let endReason: String?

    /// The time of the next firing, or `nil`. A paused schedule does not fire
    /// at this time.
    let nextFiring: DateTime?

    /// The count of firings that started a run.
    let runCount: Int

    /// The count of firings that were skipped.
    let skippedCount: Int

    /// The count of firings that were missed.
    let missedCount: Int

    /// The result of the last firing that ended, or `nil`.
    let lastResult: String?

    /// Makes the object of a task.
    ///
    /// - Parameter task: The task.
    init(_ task: AgentScheduledTask) {
        id = ToolkitID(task.id.description)
        sessionId = task.owner.map { ToolkitID($0.description) }
        title = task.name
        agent = ToolkitID(task.agent)
        prompt = task.prompt
        schedule = task.schedule
        timeZone = task.timeZoneIdentifier
        until = task.end.map { DateTime($0) }
        count = task.maxRuns
        enabled = task.state == .active
        state = AgentsGraphScheduleState(task.state)
        endReason = task.endReason
        nextFiring = task.nextFiring.map { DateTime($0) }
        runCount = task.runCount
        skippedCount = task.skippedCount
        missedCount = task.missedCount
        lastResult = task.lastResult
    }
}

/// The `ScheduleChange` object: one change of the schedules.
///
/// Graphiti maps one Swift type to one GraphQL type, and ``IDChange`` is
/// `AgentChange`. Thus this type holds the ``IDChange`` of a schedule.
struct AgentsGraphScheduleChange: Sendable {
    /// The change, in the shared shape.
    let change: IDChange
}

/// The arguments of `Query.schedules`: the page, and the session.
struct AgentsGraphSchedulesArguments: Codable, Sendable {
    /// The most schedules of the page, or `nil` for
    /// `ListPaging.defaultSize`.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The session whose schedules to give, or `nil` for each session.
    let sessionId: ToolkitID?

    /// The query that each schedule of the page must pass, or `nil` for each
    /// schedule.
    let filter: String?
}

/// The arguments of `Query.schedule`.
struct AgentsGraphScheduleArguments: Codable, Sendable {
    /// The id of the schedule.
    let id: ToolkitID
}

// MARK: - Resolvers

extension AgentsGraphResolver {
    /// Resolves `Query.scheduleCursor`.
    ///
    /// - Parameter context: The context of the call.
    /// - Returns: The cursor of the newest change of the schedules when the
    ///   call started.
    func scheduleCursor(context: AgentsGraphContext, arguments _: NoArguments) -> String {
        context.scheduleCursor
    }

    /// Resolves `Query.schedules`: one page of the schedules
    /// (``AgentsPaging``), the page of `list schedules` of the tool.
    ///
    /// - Parameter arguments: The page, the session or none, and the filter.
    /// - Returns: The page of the schedules of each runner of the registry, or
    ///   only of those of the session, oldest first. An id that no session
    ///   has gives none. With a filter, only the schedules that pass it, as in
    ///   `list schedules`. The session is a part of the identity of the list.
    /// - Throws: `SearchQueryError` (`INVALID_QUERY`) for a filter that does
    ///   not parse. `PageError` for a `first` below one or an `after` that is
    ///   not a cursor of the list.
    func schedules(
        context _: AgentsGraphContext, arguments: AgentsGraphSchedulesArguments
    ) async throws -> AgentsGraphPage<AgentsGraphSchedule> {
        let request = try PageRequest(size: arguments.first, cursor: arguments.after)
        let tasks = await tasks(ofSession: arguments.sessionId)
        let page = try AgentsPaging.page(
            of: tasks.map(AgentScheduleSearchEntry.init), filter: arguments.filter, request: request,
            list: AgentsPaging.schedulesList, parts: arguments.sessionId.map { [AgentsPaging.sessionPart($0.text)] } ?? [])
        return AgentsGraphPage(page) { entry in AgentsGraphSchedule(entry.task) }
    }

    /// Gives the tasks of each runner of the registry, or of one session.
    ///
    /// - Parameter sessionId: The session, or `nil` for each session.
    /// - Returns: The tasks, oldest first. An id that no session has gives
    ///   none.
    private func tasks(ofSession sessionId: ToolkitID?) async -> [AgentScheduledTask] {
        guard let sessionId else {
            return await directory.tasks()
        }
        guard let session = ULID(writtenAs: sessionId.text) else { return [] }
        return await directory.tasks(ofSession: session)
    }

    /// Resolves `Query.schedule`.
    ///
    /// - Parameter arguments: The id of the schedule.
    /// - Returns: The schedule, or `nil` when no schedule has the id.
    func schedule(
        context _: AgentsGraphContext, arguments: AgentsGraphScheduleArguments
    ) async -> AgentsGraphSchedule? {
        guard let id = ULID(writtenAs: arguments.id.text) else { return nil }
        return await directory.task(id: id).map(AgentsGraphSchedule.init)
    }

    /// Resolves the source stream of `Subscription.scheduleChanges`.
    ///
    /// - Parameter arguments: The cursor to resume after.
    /// - Returns: The changes after the cursor, or only the changes after the
    ///   start of the subscription when there is no cursor. The stream ends
    ///   with `RESYNC_REQUIRED` when the log cannot resume after the cursor.
    func scheduleChanges(
        context _: AgentsGraphContext, arguments: AgentsGraphChangesArguments
    ) async -> ChangeLog<ChangedIDs>.Changes {
        await directory.changeLog.changes(after: arguments.after)
    }
}
