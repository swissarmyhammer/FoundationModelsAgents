import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Testing
import ULID

/// Pins the schedule operations of the `agents` tool: `schedule agent`,
/// `list schedules`, `show schedule`, `edit schedule`, `pause schedule`,
/// `resume schedule`, `cancel schedule` and `start schedule` (`run schedule` by
/// the verb alias), and the catalog verbs that name them.
@Suite("Schedule operations")
struct ScheduleOperationsTests {
    /// A model-visible agent of the fixture library.
    private static let agent = "code-reviewer"

    /// The fixture agent with `disable-model-invocation: true`.
    private static let hiddenAgent = "release-manager"

    /// The prompt of each task.
    private static let prompt = "schedule-ops: review the open changes"

    /// Calls `schedule agent` with `fields`, the prompt, and `count`.
    ///
    /// - Parameters:
    ///   - harness: The tool harness.
    ///   - fields: The text fields other than the prompt.
    ///   - count: The `count` field, or `nil` for none.
    /// - Returns: The answer.
    private static func schedule(
        _ harness: AgentsToolHarness, _ fields: [String: String], count: Int? = nil
    ) async throws -> String {
        var properties: [(String, any ConvertibleToGeneratedContent)] =
            fields.merging(["prompt": prompt, "op": "schedule agent"]) { given, _ in given }.map { ($0.key, $0.value) }
        if let count {
            properties.append(("count", count))
        }
        return try await harness.tool.call(
            arguments: GeneratedContent(properties: properties, uniquingKeysWith: { _, last in last }))
    }

    /// The forms of `show schedules`: the aliases of the verb, the
    /// separators, no separator, and the reverse order.
    private static let showSchedulesForms = [
        "show schedules", "get schedules", "read schedules", "show_schedules", "Show-Schedules", "showSchedules",
        "schedules show", "schedulesShow"
    ]

    /// The id in the first line of a `schedule agent` answer.
    ///
    /// - Parameter answer: The answer.
    /// - Returns: The id.
    private static func id(in answer: String) throws -> String {
        let open = try #require(answer.firstIndex(of: "("))
        let close = try #require(answer[open...].firstIndex(of: ")"))
        return String(answer[answer.index(after: open)..<close])
    }

    // MARK: - schedule agent

    @Test("schedule agent shows the normalized schedule, the time zone, the next 3 firings and the end")
    func createAnswer() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await Self.schedule(
            harness, ["schedule": "0 9 * * *", "agent": Self.agent, "timeZone": "UTC", "title": "morning review"])

        #expect(answer.hasPrefix("Scheduled task \"morning review\" ("))
        #expect(answer.contains("Schedule: 0 9 * * * (GMT)"))
        let firingLines = answer.split(separator: "\n").filter { $0.hasPrefix("- ") && $0.hasSuffix("T09:00:00Z") }
        #expect(firingLines.count == 3)
        #expect(answer.contains("Ends: "))
        let tasks = await harness.runner.scheduledTasks(owner: nil)
        #expect(tasks.map(\.id.description) == [try Self.id(in: answer)])
        #expect(tasks.first?.agent == Self.agent)
        #expect(tasks.first?.prompt == Self.prompt)
    }

    @Test("the agent defaults to the default agent")
    func agentDefaultsToDefault() async throws {
        let layer = try TemporaryLayer.make(holding: [
            "AGENT.md": AgentFolderFixture.agentText(name: "Main"),
            AgentFolderFixture.documentPath(of: Self.agent): AgentFolderFixture.agentText(name: Self.agent)
        ])
        defer { try? layer.delete() }
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }

        let answer = try await Self.schedule(harness, ["schedule": "every 10 minutes"])

        #expect(answer.contains("agent \(AgentCatalog.defaultAgentID)"))
        #expect(await harness.runner.scheduledTasks(owner: nil).first?.agent == AgentCatalog.defaultAgentID)
    }

    @Test("a count and an until show as the end")
    func countAndUntil() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let counted = try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent], count: 3)
        let until = try await Self.schedule(
            harness,
            ["schedule": "every 10 minutes", "agent": Self.agent, "until": "2999-01-01T00:00:00Z", "timeZone": "UTC"])

        #expect(counted.contains("Ends: after 3 firings"))
        #expect(until.contains("Ends: 2999-01-01T00:00:00Z"))
    }

    @Test("schedule agent refuses with a corrective, and makes no task")
    func refusals() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let cases: [([String: String], String)] = [
            (["schedule": "every 30 seconds", "agent": Self.agent], "1 minute"),
            (["schedule": "weekdays at 9", "agent": Self.agent], "cron"),
            (["schedule": "every 10 minutes", "agent": "no-such-agent"], "No agent has the name no-such-agent."),
            (["schedule": "every 10 minutes", "agent": Self.hiddenAgent], "No agent has the name \(Self.hiddenAgent)."),
            (["schedule": "every 10 minutes"], "No agent has the name default."),
            (["schedule": "every 10 minutes", "agent": Self.agent, "timeZone": "Mars/Base"], "Mars/Base"),
            (["schedule": "every 10 minutes", "agent": Self.agent, "until": "2001-01-01T00:00:00Z"], "past"),
            (["schedule": "every 10 minutes", "agent": Self.agent, "until": "soon"], "until")
        ]
        for (fields, expected) in cases {
            let answer = try await Self.schedule(harness, fields)
            #expect(answer.contains(expected), "\(fields) gave: \(answer)")
        }
        let zeroCount = try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent], count: 0)
        #expect(zeroCount.contains("count"))
        let blank = try await harness.call(
            "schedule agent", ["schedule": "every 10 minutes", "agent": Self.agent, "prompt": "  "])
        #expect(blank == AgentsToolText.blankPrompt)
        #expect(await harness.runner.scheduledTasks(owner: nil).isEmpty)
    }

    // MARK: - Forgiving field names

    @Test("schedule agent takes the common other names of its fields")
    func forgivingCreateFields() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call(
            "schedule agent",
            [
                "cron": "0 9 * * *", "task": Self.prompt, "agent_name": Self.agent, "label": "nightly",
                "tz": "UTC", "end_date": "2999-01-01T00:00:00Z"
            ])

        #expect(answer.hasPrefix("Scheduled task \"nightly\" ("), "\(answer)")
        let task = try #require(await harness.runner.scheduledTasks(owner: nil).first)
        #expect(task.agent == Self.agent)
        #expect(task.prompt == Self.prompt)
        #expect(task.schedule == "0 9 * * *")
        #expect(task.timeZoneIdentifier == "GMT")
        #expect(task.end == ISO8601DateFormatter().date(from: "2999-01-01T00:00:00Z"))
    }

    @Test("the id operations take schedule_id and task_id")
    func forgivingIDFields() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))

        let got = try await harness.call("get schedule", ["schedule_id": id])
        let paused = try await harness.call("pause schedule", ["taskId": id])

        #expect(got.contains(Self.prompt))
        #expect(paused.contains("paused"))
    }

    // MARK: - The other operations

    @Test("list schedules shows each task with its fields")
    func listSchedules() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        #expect(try await harness.call("list schedules") == AgentsToolScheduleText.noSchedules)
        let id = try Self.id(
            in: try await Self.schedule(
                harness, ["schedule": "every 10 minutes", "agent": Self.agent, "title": "tidy", "timeZone": "UTC"]))

        let listed = try await harness.call("list schedules")

        #expect(listed.contains(id))
        #expect(listed.contains("\"tidy\""))
        #expect(listed.contains("agent \(Self.agent)"))
        #expect(listed.contains("every 10 minutes (GMT)"))
        #expect(listed.contains("active"))
        #expect(listed.contains("next "))
        #expect(listed.contains("runs 0, skipped 0, missed 0"))
        #expect(listed.contains("ends "))
        #expect(!listed.contains("Last results:"))
    }

    /// Makes two tasks with a last result, for the tests of the listing.
    ///
    /// - Returns: The tasks.
    private static func tasksWithResults() async throws -> [AgentScheduledTask] {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        for _ in 0..<2 {
            _ = try await schedule(harness, ["schedule": "every 10 minutes", "agent": agent])
        }
        return await harness.runner.scheduledTasks(owner: nil).map { task in
            var task = task
            task.lastResult = "First line.\n" + String(repeating: "x", count: 300)
            return task
        }
    }

    /// Gives the listing of `tasks` with a room, where one character is one
    /// token.
    ///
    /// - Parameters:
    ///   - tasks: The tasks.
    ///   - room: The free tokens, or `nil` when they are not known.
    /// - Returns: The listing.
    private static func listing(of tasks: [AgentScheduledTask], room: Int?) async throws -> String {
        try await AgentsToolScheduleText.listing(
            try AgentsPaging.page(
                of: tasks.map(AgentScheduleSearchEntry.init), filter: nil, request: PageRequest(size: nil, cursor: nil),
                list: AgentsPaging.schedulesList),
            whenEmpty: AgentsToolScheduleText.noSchedules, pages: AgentsToolPage(op: ListSchedules.opString, moreSentence: ""),
            in: ModelTextBudget(tokensLeft: { room }, countTokens: { $0.count }))
    }

    @Test("list schedules gives each full last result when it fits")
    func fullLastResults() async throws {
        let tasks = try await Self.tasksWithResults()

        let unlimited = try await Self.listing(of: tasks, room: nil)
        let exact = try await Self.listing(of: tasks, room: unlimited.count)

        #expect(tasks.count == 2)
        for task in tasks {
            #expect(unlimited.contains("- \(task.id): \(try #require(task.lastResult))"))
        }
        #expect(!unlimited.contains("[cut:"))
        #expect(exact == unlimited)
    }

    @Test("list schedules marks a cut of the last results, and keeps the line of each task")
    func cutLastResults() async throws {
        let tasks = try await Self.tasksWithResults()
        let full = try await Self.listing(of: tasks, room: nil)

        let cut = try await Self.listing(of: tasks, room: full.count - 1)

        #expect(cut.count < full.count)
        #expect(cut.contains("[cut: characters 0 to "))
        #expect(cut.hasSuffix(#"call the tool "agents" with {"op": "show schedule", "id": "<id>"}.]"#))
        for task in tasks {
            #expect(cut.contains(AgentsToolScheduleText.line(of: task)))
        }
    }

    @Test("list schedules uses the text budget of its call")
    func listUsesTheBudgetOfTheCall() async throws {
        let harness = try await AgentsToolHarness.make(
            script: ScriptedAgentScript([ScriptedAgentPlay(key: Self.prompt, steps: [.finalText("reviewed")])]))
        defer { try? harness.delete() }
        let session = ULID()
        let call = ToolContext(
            sessionID: session, runPlane: RunPlane(workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: ToolVocabulary.agentsToolName, op: ListSchedules.opString,
            completionToken: ToolContext.makeCompletionToken(), isCancelled: { false },
            modelTextBudget: ModelTextBudget(tokensLeft: { 0 }, countTokens: { $0.count }))

        let listed = try await ToolContext.$current.withValue(call) {
            let id = try Self.id(
                in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))
            _ = try await harness.call("run schedule", ["id": id])
            for run in await harness.runner.runs { _ = await run.finalState() }
            while await harness.runner.scheduledTasks(owner: session).first?.lastResult == nil {
                try await Task.sleep(for: .milliseconds(5))
            }
            return try await harness.call("list schedules")
        }

        #expect(listed.contains("[cut: characters 0 to 0 of "))
    }

    @Test("show, pause, resume and cancel schedule change and show one task")
    func lifecycle() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))

        let got = try await harness.call("show schedule", ["id": id])
        let paused = try await harness.call("pause schedule", ["id": id])
        let pausedState = await harness.runner.scheduledTasks(owner: nil).first?.state
        let resumed = try await harness.call("resume schedule", ["id": id])
        let cancelled = try await harness.call("cancel schedule", ["id": id])

        #expect(got.contains(Self.prompt))
        #expect(paused.contains("paused"))
        #expect(pausedState == .paused)
        #expect(resumed.contains("active"))
        #expect(cancelled.contains("ended"))
        #expect(await harness.runner.scheduledTasks(owner: nil).first?.state == .ended)
    }

    @Test("an id that names no task of the session gives a corrective")
    func unknownID() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let other = await harness.runner.schedule(
            AgentScheduleRequest(agent: Self.agent, prompt: Self.prompt, spec: .interval(seconds: 600), owner: ULID()))

        for operation in ["show schedule", "edit schedule", "pause schedule", "resume schedule", "cancel schedule", "run schedule"] {
            let answer = try await harness.call(operation, ["id": other.id.description])
            #expect(answer == AgentsToolScheduleText.unknownSchedule(other.id.description), "\(operation)")
        }
    }

    @Test(
        "each verb of a read, and the two numbers of the noun, reach show schedule",
        arguments: ["show schedule", "showSchedule", "get schedule", "read schedule", "fetch schedule"]
            + showSchedulesForms)
    func readVerbsReachShowSchedule(operation: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))

        let shown = try await harness.call(operation, ["id": id])

        #expect(shown.contains("Prompt: \(Self.prompt)"), "\(operation) gave: \(shown)")
    }

    @Test("show schedules with no id gives the list", arguments: showSchedulesForms)
    func showSchedulesWithNoIDGivesTheList(operation: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))
        let list = try await harness.call("list schedules")
        let session = ULID().description

        #expect(try await harness.call(operation) == list)
        #expect(try await harness.call(operation, ["id": " ", "taskID": ""]) == list, "a blank id is no id")
        #expect(
            try await harness.call(operation, ["sessionId": session])
                == AgentsToolScheduleText.noSchedules(ofSession: session))
        #expect(list.contains(id))
    }

    @Test("list schedules with a sessionId lists that session, also when a different runner holds its tasks")
    func listSchedulesOfASession() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let session = ULID()
        let own = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))
        let otherRunner = harness.runHarness.makeRunner()
        let other = await otherRunner.schedule(
            AgentScheduleRequest(agent: Self.agent, prompt: Self.prompt, spec: .interval(seconds: 600), owner: session))

        let listed = try await harness.call("list schedules", ["sessionId": session.description])
        let unknown = ULID().description
        let empty = try await harness.call("list schedules", ["sessionId": unknown])
        let ownList = try await harness.call("list schedules")

        #expect(listed.contains(other.id.description))
        #expect(!listed.contains(own))
        #expect(empty == AgentsToolScheduleText.noSchedules(ofSession: unknown))
        #expect(ownList.contains(own))
        #expect(!ownList.contains(other.id.description))
        await otherRunner.stop()
    }

    // MARK: - edit schedule

    @Test("edit schedule changes the given fields only", arguments: [
        "edit schedule", "update schedule", "change schedules", "edit_schedule", "editSchedule", "schedule-edit"
    ])
    func editSchedule(operation: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))

        let answer = try await harness.call(
            operation, ["scheduleId": id, "cron": "0 9 * * *", "task": "a new task", "tz": "UTC"])

        let task = try #require(await harness.runner.scheduledTasks(owner: nil).first)
        #expect(answer == AgentsToolScheduleText.detail(of: task))
        #expect(task.schedule == "0 9 * * *")
        #expect(task.prompt == "a new task")
        #expect(task.agent == Self.agent)
        #expect(task.name == "\(Self.agent) 0 9 * * *")
    }

    @Test("edit schedule gives the correctives of schedule agent, and changes nothing")
    func editRefusals() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))
        let before = await harness.runner.scheduledTasks(owner: nil)

        let cases: [([String: String], String)] = [
            (["schedule": "every 30 seconds"], "1 minute"),
            (["prompt": " "], AgentsToolText.blankPrompt),
            (["agent": "no-such-agent"], "No agent has the name no-such-agent."),
            (["timeZone": "Mars/Base"], "Mars/Base"),
            (["until": "2001-01-01T00:00:00Z"], "past")
        ]
        for (fields, expected) in cases {
            let answer = try await harness.call("edit schedule", fields.merging(["id": id]) { given, _ in given })
            #expect(answer.contains(expected), "\(fields) gave: \(answer)")
        }

        #expect(await harness.runner.scheduledTasks(owner: nil) == before)
    }

    @Test("edit schedule refuses an ended task")
    func editOfAnEndedTask() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))
        _ = try await harness.call("cancel schedule", ["id": id])

        let answer = try await harness.call("edit schedule", ["id": id, "title": "again"])

        let task = try #require(await harness.runner.scheduledTasks(owner: nil).first)
        #expect(answer == AgentsToolScheduleText.endedSchedule(task))
        #expect(task.name != "again")
    }

    // MARK: - The verbs of the catalog

    @Test("add, create and new schedule are schedule agent", arguments: [
        "add schedule", "create_schedule", "new schedules", "addSchedule", "create-schedules", "schedule add",
        "scheduleAdd"
    ])
    func addVerbs(operation: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call(
            operation, ["schedule": "every 10 minutes", "agent": Self.agent, "prompt": Self.prompt])

        #expect(answer.hasPrefix("Scheduled task"), "\(operation) gave: \(answer)")
        #expect(await harness.runner.scheduledTasks(owner: nil).count == 1)
    }

    @Test(
        "remove, delete, rm and del schedule end the task and remove no agent",
        arguments: [
            "remove schedule", "delete schedules", "rm schedule", "del schedule", "Schedule Remove", "remove_schedule",
            "remove-schedule", "removeSchedule", "removeSchedules", "scheduleRemove", "deleteSchedule"
        ])
    func removeVerbs(operation: String) async throws {
        let layer = try TemporaryLayer.make(holdingAgent: Self.agent)
        defer { try? layer.delete() }
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))

        let byAgentName = try await harness.call(operation, ["name": Self.agent])
        let answer = try await harness.call(operation, ["id": id])

        #expect(byAgentName == AgentsToolScheduleText.unknownSchedule(Self.agent))
        #expect(answer.contains("ended"), "\(operation) gave: \(answer)")
        #expect(harness.runHarness.registry.catalog().definition(named: Self.agent) != nil)
    }

    @Test(
        "disable schedule pauses a task, enable schedule resumes it, and they change no agent",
        arguments: [
            ("disable schedule", "enable schedule"), ("disable_schedule", "enable_schedule"),
            ("disable-schedule", "enable-schedule"), ("schedule disable", "schedule enable"),
            ("disable schedules", "enable schedules"), ("disableSchedule", "enableSchedule"),
            ("schedulesDisable", "schedulesEnable")
        ])
    func enableVerbs(disable: String, enable: String) async throws {
        let layer = try TemporaryLayer.make(holdingAgent: Self.agent)
        defer { try? layer.delete() }
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))
        let files = try TemporaryLayer.snapshot(of: [layer])

        let byAgentName = try await harness.call(disable, ["name": Self.agent])
        let disabled = try await harness.call(disable, ["id": id])
        let pausedState = await harness.runner.scheduledTasks(owner: nil).first?.state
        let enabled = try await harness.call(enable, ["id": id])

        #expect(byAgentName == AgentsToolScheduleText.unknownSchedule(Self.agent))
        #expect(disabled.contains("paused"), "\(disabled)")
        #expect(pausedState == .paused)
        #expect(enabled.contains("active"), "\(enabled)")
        #expect(await harness.runner.scheduledTasks(owner: nil).first?.state == .active)
        #expect(try TemporaryLayer.snapshot(of: [layer]) == files)
    }

    @Test("all schedules is list schedules")
    func allVerb() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(try await harness.call("all schedules") == AgentsToolScheduleText.noSchedules)
    }

    // MARK: - The session of a new task

    @Test("schedule agent refuses the sessionId of a different session, and makes no task")
    func scheduleForADifferentSession() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let session = ULID()
        let known = await harness.runner.schedule(
            AgentScheduleRequest(agent: Self.agent, prompt: Self.prompt, spec: .interval(seconds: 600), owner: session))

        for sessionId in [session.description, ULID().description, "no id"] {
            for operation in ["schedule agent", "add schedule"] {
                let answer = try await Self.schedule(
                    harness,
                    ["op": operation, "schedule": "every 10 minutes", "agent": Self.agent, "sessionId": sessionId])
                #expect(answer == AgentsToolScheduleText.otherSession(sessionId), "\(operation) with \(sessionId)")
            }
        }

        #expect(await harness.runner.scheduler.allTasks().map(\.id) == [known.id])
    }

    @Test("schedule agent accepts the sessionId of the calling session")
    func scheduleForTheCallingSession() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let session = ULID()
        let call = ToolContext(
            sessionID: session, runPlane: RunPlane(workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: ToolVocabulary.agentsToolName, op: ScheduleAgent.opString,
            completionToken: ToolContext.makeCompletionToken(), isCancelled: { false })

        let answers = try await ToolContext.$current.withValue(call) {
            let own = try await Self.schedule(
                harness, ["schedule": "every 10 minutes", "agent": Self.agent, "sessionId": session.description])
            let other = try await Self.schedule(
                harness, ["schedule": "every 10 minutes", "agent": Self.agent, "sessionId": ULID().description])
            return [own, other]
        }

        let id = try Self.id(in: try #require(answers.first))
        #expect(try #require(answers.last).contains("is not your session"))
        #expect(await harness.runner.scheduler.allTasks().map(\.id.description) == [id])
        #expect(await harness.runner.scheduledTasks(owner: session).map(\.id.description) == [id])
    }

    @Test("run schedule fires a task now")
    func runSchedule() async throws {
        let harness = try await AgentsToolHarness.make(
            script: ScriptedAgentScript([ScriptedAgentPlay(key: Self.prompt, steps: [.finalText("reviewed")])]))
        defer { try? harness.delete() }
        let id = try Self.id(
            in: try await Self.schedule(harness, ["schedule": "every 10 minutes", "agent": Self.agent]))

        let answer = try await harness.call("run schedule", ["id": id])

        #expect(answer.contains("started"))
        #expect(await harness.runner.scheduledTasks(owner: nil).first?.runCount == 1)
    }
}
