import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations
import ULID

/// Schedules an agent on a timer (`schedule agent`).
///
/// Each firing starts the agent in a new child run of the calling session,
/// and the result of each firing comes to that session as mail.
@Generable
@Operation(
    verb: "schedule", noun: "agent",
    description: "Schedule an agent: each firing starts a new run, with no new call from you. Each result comes to you as mail.")
struct ScheduleAgent {
    /// The schedule text. The other names of this field and of `until`,
    /// `count`, `title` and `timeZone` are in ``AgentsAliases/toolNouns``.
    @Guide(description: AgentsToolGuides.schedule)
    var schedule: String

    /// The task of each firing.
    @Guide(description: AgentsToolGuides.prompt)
    @OperationParam(aliases: AgentsAliases.promptNames)
    var prompt: String

    /// The agent of each firing, or `nil` for the default agent. The other
    /// names are in ``AgentsAliases/toolNouns``.
    @Guide(description: AgentsToolGuides.agent)
    var agent: String?

    /// The end of a recurring task, or `nil`.
    @Guide(description: AgentsToolGuides.until)
    var until: String?

    /// The most firings of a recurring task, or `nil`.
    @Guide(description: "Optional. The most times to run.")
    var count: Int?

    /// The name of the task, or `nil` for a made name.
    @Guide(description: "Optional. A short name for the scheduled task.")
    var title: String?

    /// The time zone, or `nil` for the local time zone.
    @Guide(description: AgentsToolGuides.timeZone)
    var timeZone: String?

    /// The session that owns the task: the calling session, or `nil` for it.
    /// The operation refuses a different session.
    ///
    /// The schema of the tool has one `sessionId` field with this guide, thus
    /// the guide also names the use of `list schedules`.
    @Guide(description: AgentsToolGuides.sessionId)
    var sessionId: String?
}

extension ScheduleAgent {
    /// Reads the schedule, checks the agent and the limits, and adds the
    /// task for the calling session. The result of each firing goes to the
    /// session that owns the task, thus the operation refuses a `sessionId` of
    /// a different session and makes no task.
    ///
    /// The check is ``AgentsToolContext/scheduleRequest(from:owner:)``, which
    /// the `addSchedule` mutation of the `agents` endpoint uses too.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The new task with its normalized schedule, its time zone,
    ///   its next 3 firings and its end. A corrective for a blank prompt, an
    ///   agent that cannot run, a depth above the limit, a schedule that
    ///   cannot be read or is faster than 1 minute, a count below one, an
    ///   unknown time zone, an until that is not a later time, or a different
    ///   session.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        if let sessionId, !context.isCallingSession(sessionId) {
            return .corrective(AgentsToolScheduleText.otherSession(sessionId))
        }
        let request: AgentScheduleRequest
        do {
            request = try await context.scheduleRequest(
                from: AgentScheduleFields(
                    schedule: schedule, prompt: prompt, agent: agent, until: until, count: count, title: title,
                    timeZone: timeZone),
                owner: context.scheduleOwner)
        } catch {
            return .corrective(error.message)
        }
        let runner = context.runner
        let task = await runner.schedule(request, workSite: context.scheduleWorkSite)
        return .success(AgentsToolScheduleText.created(task, now: runner.scheduler.clock.now))
    }
}

/// Lists the scheduled agents of the session (`list schedules`).
@Generable
@Operation(verb: "list", noun: "schedules", description: "List each scheduled agent that you made, with its state.", isReadOnly: true)
struct ListSchedules {
    /// The session whose tasks to list, or `nil` for the calling session.
    @Guide(description: AgentsToolGuides.sessionId)
    var sessionId: String?

    /// The query that each task of the list must pass, or `nil` for each
    /// task (``AgentsPaging``).
    @Guide(description: AgentsToolGuides.filter)
    var filter: String?

    /// The most tasks of the page, or `nil` for `ListPaging.defaultSize`.
    /// `first`, the name of the endpoint, is an alias in the table of the
    /// noun.
    @Guide(description: AgentsToolGuides.limit)
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page. `after`,
    /// the name of the endpoint, is an alias in the table of the noun.
    @Guide(description: AgentsToolGuides.cursor)
    var cursor: String?
}

extension ListSchedules {
    /// Gives one page of the tasks of the calling session, or of the session
    /// `sessionId`: one line for each task, the last results, then the cursor
    /// of the next page while more tasks follow. With a `filter` that holds
    /// text, the list has only the tasks that pass it. The page is the page of
    /// the `schedules` query of the endpoint with the same `sessionId`, with
    /// the same cursor. With no `sessionId`, that is the `sessionId` of the
    /// calling session: the cursor is not a cursor of `schedules` with no
    /// `sessionId`, which lists the tasks of each session.
    ///
    /// The tasks of a different session can be in a different runner, thus
    /// they come from the schedules of the registry, the same source that the
    /// `agents` endpoint reads (``AgentScheduleDirectory``). The session is a
    /// part of the identity of the list (``AgentsPaging/sessionPart(_:)``),
    /// thus a cursor of one session does not open the list of another.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The page, or the text that the session has no scheduled
    ///   agents or that no task passes the filter. A filter that does not
    ///   parse, a `limit` below one or a text that is not a cursor gives a
    ///   corrective.
    /// - Throws: The error of the token counter of the host.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        let session = sessionId.flatMap { AgentDefinitionRules.holdsText($0) ? $0 : nil }
        let entries = await self.tasks(ofSession: session, in: context).map(AgentScheduleSearchEntry.init)
        let hasFilter = filter.map(AgentDefinitionRules.holdsText) ?? false
        let pages = AgentsToolPage(
            op: Self.opString, moreSentence: "More scheduled agents follow.",
            sameParameters: [session.map { _ in "sessionId" }, hasFilter ? "filter" : nil].compactMap(\.self))
        let emptyText =
            session.map(AgentsToolScheduleText.noSchedules(ofSession:)) ?? AgentsToolScheduleText.noSchedules
        let parts = [AgentsPaging.sessionPart(session ?? context.scheduleOwner?.description)]
        return try await AgentsToolPage.answer(limit: limit, cursor: cursor) { request in
            let page = try AgentsPaging.page(
                of: entries, filter: filter, request: request, list: AgentsPaging.schedulesList, parts: parts)
            if let filter, hasFilter, page.items.isEmpty, request.after == nil, !entries.isEmpty {
                return .success(
                    AgentsToolScheduleText.noMatchingSchedules(
                        unknownKeys: try AgentsPaging.unknownKeys(of: filter, in: entries)))
            }
            return .success(
                try await AgentsToolScheduleText.listing(
                    page, whenEmpty: request.after == nil ? emptyText : AgentsToolPage.noMoreItems, pages: pages,
                    in: ToolContext.current?.modelTextBudget))
        }
    }

    /// Gives the tasks of the calling session, or of a different session.
    ///
    /// - Parameters:
    ///   - session: The text of the id of the session, or `nil` for the
    ///     calling session.
    ///   - context: The shared context of the tool.
    /// - Returns: The tasks, oldest first. A text that is not the id of a
    ///   session gives none.
    private func tasks(ofSession session: String?, in context: AgentsToolContext) async -> [AgentScheduledTask] {
        guard let session else {
            return await context.runner.scheduledTasks(owner: context.scheduleOwner)
        }
        guard let id = ULID(writtenAs: session) else {
            return []
        }
        return await context.runner.registry.schedules.tasks(ofSession: id)
    }
}

/// Shows one scheduled agent (`show schedule`). The verb alias `get` gives
/// `show`, thus `get schedule` is this operation too.
@Generable
@Operation(
    verb: "show", noun: "schedule", description: "Show one scheduled agent, with its prompt and its last result.",
    isReadOnly: true)
struct ShowSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.loneScheduleIDNames)
    var id: String
}

extension ShowSchedule {
    /// Gives the detail of the task `id` of the calling session.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The detail, or a corrective for an id that names no task of
    ///   the session. A blank id gives ``AgentsToolText/blankID``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        guard AgentDefinitionRules.holdsText(id) else {
            return .corrective(AgentsToolText.blankID)
        }
        return await context.answer(forSchedule: id) { task in .success(AgentsToolScheduleText.detail(of: task)) }
    }
}

/// Changes one scheduled agent (`edit schedule`). The verb aliases `update`
/// and `change` give `edit`.
///
/// The other names of each field are in ``AgentsAliases/schedule``. `name` and
/// `scheduleName` name the `id` here, as in each other operation with the `id`
/// of a task, thus they are not aliases of `agent` or `title`. `schedule` is
/// the schedule text and `task` is the prompt, thus they do not name the `id`.
@Generable
@Operation(
    verb: "edit", noun: "schedule",
    description: "Replace the given fields of a scheduled agent, for example its schedule or its prompt. A field that you leave out does not change.")
struct EditSchedule {
    /// The id of the task.
    @Guide(description: AgentsToolGuides.id)
    var id: String

    /// The new schedule text, or `nil`.
    @Guide(description: AgentsToolGuides.schedule)
    var schedule: String?

    /// The new task of each firing, or `nil`.
    @Guide(description: AgentsToolGuides.prompt)
    var prompt: String?

    /// The new agent of each firing, or `nil`.
    @Guide(description: AgentsToolGuides.agent)
    var agent: String?

    /// The new end of a recurring task, or `nil`.
    @Guide(description: AgentsToolGuides.until)
    var until: String?

    /// The new count of firings of a recurring task, or `nil`.
    @Guide(description: "Optional. The most times to run.")
    var count: Int?

    /// The new name of the task, or `nil`.
    @Guide(description: "Optional. A short name for the scheduled task.")
    var title: String?

    /// The new time zone, or `nil`.
    @Guide(description: AgentsToolGuides.timeZone)
    var timeZone: String?

    /// `true` to resume the task, `false` to pause it, or `nil`. The guide text
    /// is the same in `add agent` and `edit agent`, because the fused schema
    /// has one `enabled` field.
    @Guide(description: AgentsToolGuides.enabled)
    var enabled: Bool?
}

extension EditSchedule {
    /// Changes the given fields of the task `id` of the calling session.
    ///
    /// The check is ``AgentsToolContext/scheduleEdit(from:of:)``, which the
    /// `updateSchedule` mutation of the `agents` endpoint uses too.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The detail of the changed task. A corrective for an id that
    ///   names no task of the session, for an ended task, or for a field that
    ///   is not valid.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.answer(forSchedule: id) { task in
            do throws(AgentScheduleInputError) {
                let edit = try await context.scheduleEdit(
                    from: AgentScheduleFields(
                        schedule: schedule, prompt: prompt, agent: agent, until: until, count: count, title: title,
                        timeZone: timeZone, enabled: enabled),
                    of: task)
                let edited = await context.runner.scheduler.edit(id: task.id, with: edit) ?? task
                return .success(AgentsToolScheduleText.detail(of: edited))
            } catch {
                return .corrective(error.message)
            }
        }
    }
}

/// Ends one scheduled agent (`cancel schedule`).
@Generable
@Operation(
    verb: "cancel", noun: "schedule",
    description: "End a scheduled agent for good: you cannot resume it. A run that works now goes on.")
struct CancelSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.loneScheduleIDNames)
    var id: String
}

extension CancelSchedule {
    /// Ends the task `id` of the calling session.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The detail of the ended task, or a corrective.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.answer(forSchedule: id) { task in
            let ended = await context.runner.cancelSchedule(id: task.id) ?? task
            return .success(AgentsToolScheduleText.detail(of: ended))
        }
    }
}

/// Pauses one scheduled agent (`pause schedule`).
@Generable
@Operation(
    verb: "pause", noun: "schedule",
    description: "Pause a scheduled agent: it does not run on its schedule until you resume it.")
struct PauseSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.loneScheduleIDNames)
    var id: String
}

extension PauseSchedule {
    /// Pauses the task `id` of the calling session.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The detail of the task, or a corrective.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.answer(forSchedule: id) { task in
            let paused = await context.runner.pauseSchedule(id: task.id) ?? task
            return .success(AgentsToolScheduleText.detail(of: paused))
        }
    }
}

/// Resumes one paused scheduled agent (`resume schedule`).
@Generable
@Operation(
    verb: "resume", noun: "schedule",
    description: "Resume a paused scheduled agent: it runs on its schedule again. The firings of the pause do not run.")
struct ResumeSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.loneScheduleIDNames)
    var id: String
}

extension ResumeSchedule {
    /// Resumes the task `id` of the calling session.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The detail of the task, or a corrective.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.answer(forSchedule: id) { task in
            let resumed = await context.runner.resumeSchedule(id: task.id) ?? task
            return .success(AgentsToolScheduleText.detail(of: resumed))
        }
    }
}

/// Fires one scheduled agent now (`start schedule`). The verb alias `run`
/// of the tool gives `start`, thus `run schedule` is this operation too.
@Generable
@Operation(
    verb: "start", noun: "schedule",
    description: "Run a scheduled agent now, one time. Its schedule does not change.")
struct StartSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.loneScheduleIDNames)
    var id: String
}

extension StartSchedule {
    /// Fires the task `id` of the calling session now.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The id of the started run, or why no run started, or a
    ///   corrective.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.answer(forSchedule: id) { task in
            .success(AgentsToolScheduleText.ran(await context.runner.scheduler.runNow(id: task.id), of: task))
        }
    }
}

extension AgentsToolContext {
    /// Tells if a `sessionId` names the calling session.
    ///
    /// - Parameter sessionId: The id that the model gave. `nil` and blank text
    ///   are the calling session.
    /// - Returns: `false` for a different session, for a text that is not an
    ///   id, and for each id outside a Router session.
    func isCallingSession(_ sessionId: String?) -> Bool {
        guard let sessionId, AgentDefinitionRules.holdsText(sessionId) else { return true }
        guard let session = ULID(writtenAs: sessionId) else { return false }
        return session == scheduleOwner
    }

    /// The session that owns the scheduled agents of this tool: the session
    /// of the call, or `nil` outside a Router session (the host).
    var scheduleOwner: ULID? {
        ToolContext.current?.sessionID
    }

    /// Opens the lease of a firing in the work registry of the session of the
    /// call, or `nil` outside a Router session.
    var scheduleWorkSite: AgentScheduleWorkSite? {
        guard let call = ToolContext.current else { return nil }
        return { id in call.beginBackgroundWork(.childSession, id: id) }
    }

    /// Gives the corrective for an agent that a scheduled agent cannot run,
    /// or `nil` when it can.
    ///
    /// The agent must be one that `start agent` of this tool can start, or
    /// the default agent of the catalog. An agent that is off gives the text
    /// that tells how to turn it on. The depth of a firing must be within
    /// ``AgentEnvironment/maxDepth``.
    ///
    /// - Parameter name: The name of the agent.
    /// - Returns: The corrective, or `nil`.
    func scheduleCorrective(forAgent name: String) -> String? {
        let startable = startableAgents()
        let catalog = runner.registry.catalog()
        let isDefault = name == AgentCatalog.defaultAgentID
        if let corrective = disabledCorrective(
            forAgent: name, startable: startable.map(\.id), includesDefault: true)
        {
            return corrective
        }
        guard (isDefault && catalog.defaultAgent != nil) || startable.contains(where: { $0.id == name }) else {
            return AgentsToolText.unknownAgent(name, available: startable.map(\.id))
        }
        let maxDepth = runner.environment.maxDepth
        guard childDepth <= maxDepth else {
            return AgentsToolText.atDepthLimit(maxDepth: maxDepth)
        }
        return nil
    }

    /// Finds the task `id` of the calling session, and gives the answer of
    /// `body` for it.
    ///
    /// - Parameters:
    ///   - id: The id that the model gave.
    ///   - body: Gives the answer for the task.
    /// - Returns: The answer of `body`, or the unknown-schedule corrective.
    func answer(
        forSchedule id: String, _ body: (AgentScheduledTask) async -> AgentsToolAnswer
    ) async -> AgentsToolAnswer {
        guard let taskID = ULID(writtenAs: id),
            let task = await runner.scheduledTask(id: taskID), task.owner == scheduleOwner
        else {
            return .corrective(AgentsToolScheduleText.unknownSchedule(id))
        }
        return await body(task)
    }
}
