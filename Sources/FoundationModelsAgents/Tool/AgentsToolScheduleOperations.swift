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
    description: "Run an agent on a schedule. Each firing is a new run, and its result comes to you as mail.")
struct ScheduleAgent {
    /// The schedule text. The other names of this field and of `until`,
    /// `count`, `title` and `timeZone` are in ``AgentsAliases/toolNouns``.
    @Guide(
        description: """
            When to run: a 5-field cron expression (0 9 * * 1-5), one ISO date and time \
            (2026-11-10T09:00), an interval (every 10 minutes), or plain English (weekdays at 9 AM). \
            The shortest schedule is 1 minute.
            """)
    var schedule: String

    /// The task of each firing.
    @Guide(description: "The full task of each firing. The agent sees only this text.")
    @OperationParam(aliases: ["task", "message", "instructions", "instruction", "text", "query", "job"])
    var prompt: String

    /// The agent of each firing, or `nil` for the default agent. The other
    /// names are in ``AgentsAliases/toolNouns``.
    @Guide(description: "Optional. The name of the agent to run. Leave it out to run the default agent.")
    var agent: String?

    /// The end of a recurring task, or `nil`.
    @Guide(description: "Optional. An ISO date and time after which the task stops. Default: no end.")
    var until: String?

    /// The most firings of a recurring task, or `nil`.
    @Guide(description: "Optional. The most times to run.")
    var count: Int?

    /// The name of the task, or `nil` for a made name.
    @Guide(description: "Optional. A short name for the scheduled task.")
    var title: String?

    /// The time zone, or `nil` for the local time zone.
    @Guide(description: "Optional. An IANA time zone, for example America/New_York. Default: the local time zone.")
    var timeZone: String?

    /// The session that owns the task: the calling session, or `nil` for it.
    /// The operation refuses a different session.
    ///
    /// The schema of the tool has one `sessionId` field with this guide, thus
    /// the guide also names the use of `list schedules`.
    @Guide(description: "Optional. For list schedules: the id of the session that owns the scheduled agents. Leave it out for your session. schedule agent takes only the id of your session.")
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
@Operation(verb: "list", noun: "schedules", description: "List each scheduled agent that you made, with its state.")
struct ListSchedules {
    /// The session whose tasks to list, or `nil` for the calling session.
    @Guide(description: "Optional. The id of the session that owns the scheduled agents. Leave it out for your session.")
    var sessionId: String?
}

extension ListSchedules {
    /// Gives one line for each task of the calling session, or of the
    /// session `sessionId`.
    ///
    /// The tasks of a different session can be in a different runner, thus
    /// they come from the schedules of the registry, the same source that the
    /// `agents` endpoint reads (``AgentScheduleDirectory``).
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The lines and the last results, or the text that the
    ///   session has no scheduled agents.
    /// - Throws: The error of the token counter of the host.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        let budget = ToolContext.current?.modelTextBudget
        guard let sessionId, AgentDefinitionRules.holdsText(sessionId) else {
            let tasks = await context.runner.scheduledTasks(owner: context.scheduleOwner)
            return .success(
                try await AgentsToolScheduleText.listing(
                    of: tasks, whenEmpty: AgentsToolScheduleText.noSchedules, in: budget))
        }
        var tasks: [AgentScheduledTask] = []
        if let session = ULID(writtenAs: sessionId) {
            tasks = await context.runner.registry.schedules.tasks(ofSession: session)
        }
        return .success(
            try await AgentsToolScheduleText.listing(
                of: tasks, whenEmpty: AgentsToolScheduleText.noSchedules(ofSession: sessionId), in: budget))
    }
}

/// Shows one scheduled agent (`show schedule`). The verb alias `get` gives
/// `show`, thus `get schedule` is this operation too.
@Generable
@Operation(verb: "show", noun: "schedule", description: "Show one scheduled agent, with its prompt and its last result.")
struct ShowSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: "The id of the scheduled agent.")
    @OperationParam(aliases: ["schedule", "task"])
    var id: String
}

extension ShowSchedule {
    /// Gives the detail of the task `id` of the calling session.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The detail, or a corrective for an id that names no task of
    ///   the session.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.answer(forSchedule: id) { task in .success(AgentsToolScheduleText.detail(of: task)) }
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
    description: "Change a scheduled agent. A field that you leave out does not change.")
struct EditSchedule {
    /// The id of the task.
    @Guide(description: "The id of the scheduled agent.")
    var id: String

    /// The new schedule text, or `nil`.
    @Guide(description: "Optional. When to run, as in schedule agent.")
    var schedule: String?

    /// The new task of each firing, or `nil`.
    @Guide(description: "Optional. The full task of each firing. The agent sees only this text.")
    var prompt: String?

    /// The new agent of each firing, or `nil`.
    @Guide(description: "Optional. The name of the agent to run.")
    var agent: String?

    /// The new end of a recurring task, or `nil`.
    @Guide(description: "Optional. An ISO date and time after which the task stops.")
    var until: String?

    /// The new count of firings of a recurring task, or `nil`.
    @Guide(description: "Optional. The most times to run.")
    var count: Int?

    /// The new name of the task, or `nil`.
    @Guide(description: "Optional. A short name for the scheduled task.")
    var title: String?

    /// The new time zone, or `nil`.
    @Guide(description: "Optional. An IANA time zone, for example America/New_York.")
    var timeZone: String?

    /// `true` to resume the task, `false` to pause it, or `nil`. The guide text
    /// is the same in `add agent`, because the fused schema has one `enabled`
    /// field.
    @Guide(description: "Optional. For add agent, false makes a disabled agent, and the default is true; do not give it with content. For edit schedule, false pauses the scheduled agent, and true resumes it.")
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
    description: "Stop a scheduled agent for good. A run that works now goes on.")
struct CancelSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: "The id of the scheduled agent.")
    @OperationParam(aliases: ["schedule", "task"])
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
@Operation(verb: "pause", noun: "schedule", description: "Pause a scheduled agent until you resume it.")
struct PauseSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: "The id of the scheduled agent.")
    @OperationParam(aliases: ["schedule", "task"])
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
    description: "Resume a paused scheduled agent. The firings of the pause do not run.")
struct ResumeSchedule {
    /// The id of the task. The other names are in ``AgentsAliases/schedule``,
    /// with `schedule` and `task` of this field
    /// (``AgentsAliases/scheduleNames``).
    @Guide(description: "The id of the scheduled agent.")
    @OperationParam(aliases: ["schedule", "task"])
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
    @Guide(description: "The id of the scheduled agent.")
    @OperationParam(aliases: ["schedule", "task"])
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
