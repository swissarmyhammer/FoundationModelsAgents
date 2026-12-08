import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Operations
import Testing

/// Pins the alias tables of the nouns `agent` and `schedule`: each alias
/// resolves in the `agents` tool and in the `agents` endpoint (D250, D251).
///
/// Each expected name is a literal of this suite, not a read of
/// `AgentsAliases`. Thus a name that a table loses fails a case here.
@Suite("Agents aliases")
struct AgentsAliasesTests {
    // MARK: - Constants

    /// The id of the agent that the tests read and write.
    private static let id = AgentFolderFixture.helperID

    /// A name that no agent and no run has.
    private static let unknownName = "nobody"

    /// A second name that no agent has.
    private static let otherName = "somebody"

    /// The display name that a call gives in `name`. It is not a valid id.
    private static let displayName = AgentFolderFixture.displayName

    /// The prompt of a call. No test starts a run.
    private static let prompt = "aliases: review the change"

    /// The path of a different file of an agent, relative to its folder.
    private static let notesPath = "notes.md"

    /// The text of a valid `AGENT.md` of ``id``.
    private static let agentText = AgentFolderFixture.agentText(name: id)

    /// The aliases of the id of an agent, in the tool and in each input of
    /// the endpoint. `name` is not in the list: it is the display name in
    /// two inputs.
    private static let agentIDAliases = [
        "agent", "agentName", "agentID", "agentId", "agentType", "subagent", "subagentType", "agent_name",
        "subagent_type"
    ]

    /// The aliases of the id of an agent that are also aliases of the id of a
    /// run, in `check agent`, `cancel agent` and `send agent`.
    private static let runIDAliases = ["agent", "agentID", "agentId"]

    /// The aliases of the id of an agent that name only an agent, never a run.
    private static let agentOnlyAliases = agentIDAliases.filter { !runIDAliases.contains($0) }

    /// The aliases of the id of a schedule.
    private static let scheduleIDAliases = [
        "scheduleID", "scheduleId", "taskID", "taskId", "schedule", "task", "jobID", "jobId", "name", "scheduleName",
        "schedule_id"
    ]

    /// The forms of `show agents`: the aliases of the verb, the separators,
    /// no separator, and the reverse order.
    private static let showAgentsForms = [
        "show agents", "get agents", "read agents", "fetch agents", "show_agents", "Show-Agents", "showAgents",
        "getAgents", "agents show", "agentsShow"
    ]

    /// The aliases of the layer.
    private static let layerAliases = ["source", "target"]

    /// The aliases that one operation declares on one of its parameters, and
    /// the list of ``AgentsAliases`` that they must be.
    struct DeclaredAliases: Sendable, CustomTestStringConvertible {
        /// The op of the operation, for example `show agent`.
        let op: String

        /// The aliases that the operation declares on the parameter, or `nil`
        /// when the operation has no such parameter.
        let declared: [String]?

        /// The list of ``AgentsAliases`` that the operation must declare.
        let table: [String]

        /// The name of the case in the test report: the op.
        var testDescription: String { op }

        /// Reads the aliases that an operation declares on a parameter.
        ///
        /// - Parameters:
        ///   - operation: The operation.
        ///   - parameter: The canonical name of the parameter.
        ///   - table: The list of ``AgentsAliases`` that the operation must
        ///     declare.
        init(_ operation: AnyOperation<AgentsToolContext>, parameter: String, table: [String]) {
            op = operation.opString
            declared = operation.parameters.first { $0.name == parameter }?.aliases
            self.table = table
        }
    }

    /// The operations on one agent or one schedule that declare a list of
    /// ``AgentsAliases`` on their `id`.
    static let declaredIDAliases: [DeclaredAliases] =
        [
            AnyOperation(ShowAgent.self), AnyOperation(TrashAgent.self), AnyOperation(RestoreAgent.self),
            AnyOperation(EnableAgent.self), AnyOperation(DisableAgent.self)
        ].map { DeclaredAliases($0, parameter: "id", table: AgentsAliases.idNamesWithNoDisplayName) }
        + [
            AnyOperation(ShowSchedule.self), AnyOperation(CancelSchedule.self), AnyOperation(PauseSchedule.self),
            AnyOperation(ResumeSchedule.self), AnyOperation(StartSchedule.self)
        ].map { DeclaredAliases($0, parameter: "id", table: AgentsAliases.loneScheduleIDNames) }

    // MARK: - The tool: agents

    @Test("add, edit and remove agent take each name of the id", arguments: ["id"] + agentIDAliases)
    func writeOperationsTakeEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let added = try await fixture.harness.call("add agent", [key: Self.id, "content": Self.agentText])
        let edited = try await fixture.harness.call("edit agent", [key: Self.id, "content": Self.agentText])
        let removed = try await fixture.harness.call("remove agent", [key: Self.id])

        #expect(added.hasPrefix("Added the agent `\(Self.id)`"), "\(added)")
        #expect(edited.hasPrefix("Edited the agent `\(Self.id)`"), "\(edited)")
        #expect(removed.hasPrefix("Moved the agent `\(Self.id)`"), "\(removed)")
    }

    @Test("remove agent takes name for the id")
    func removeAgentOperationTakesName() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call("remove agent", ["name": Self.id])

        #expect(answer.hasPrefix("Moved the agent `\(Self.id)`"), "\(answer)")
    }

    @Test(
        "add agent and edit agent with a name and no id ask for the id, and change no file",
        arguments: ["add agent", "edit agent", "create agents", "update_agent"])
    func nameIsNotTheIDOfAnAddOrAnEdit(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: op.hasPrefix("e") || op.hasPrefix("u") ? [Self.id] : [])
        defer { fixture.delete() }
        let before = try TemporaryLayer.snapshot(of: [fixture.user, fixture.project])

        let answer = try await fixture.harness.call(op, ["name": Self.id, "description": Self.prompt])

        #expect(answer.contains("Missing required parameter(s): id."), "\(answer)")
        #expect(try TemporaryLayer.snapshot(of: [fixture.user, fixture.project]) == before)
    }

    /// An alias of the id fills only `id`, not the name to show. The agent
    /// `default` is the one agent whose name can differ from its id, thus it
    /// shows a wrong write.
    @Test("edit agent with an alias of the id does not change the name to show", arguments: agentIDAliases)
    func editWithAnIDAliasKeepsTheDisplayName(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        try fixture.user.write(
            AgentFolderFixture.agentText(name: Self.displayName), at: AgentDocumentPath.documentName)
        let registry = fixture.harness.runHarness.registry
        try await registry.reload()

        _ = try await fixture.harness.call(
            "edit agent", [key: AgentFolderFixture.defaultAgentID, "description": Self.prompt])
        let definition = try #require(registry.catalog().definition(named: AgentFolderFixture.defaultAgentID))

        #expect(definition.description == Self.prompt)
        #expect(definition.name == Self.displayName)
    }

    @Test("add agent with an alias of the id and no name shows the id", arguments: agentIDAliases)
    func addWithAnIDAliasShowsTheID(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.call("add agent", [key: Self.id, "description": Self.prompt])
        let definition = fixture.harness.runHarness.registry.catalog().definition(named: Self.id)

        #expect(answer.hasPrefix("Added the agent `\(Self.id)`"), "\(answer)")
        #expect(definition?.name == Self.id)
    }

    @Test("edit agent takes an id and a different name to show")
    func editTakesAnIDAndADisplayName() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        try fixture.user.write(Self.agentText, at: AgentDocumentPath.documentName)
        let registry = fixture.harness.runHarness.registry
        try await registry.reload()

        let answer = try await fixture.harness.call(
            "edit agent", ["agentName": AgentFolderFixture.defaultAgentID, "name": Self.displayName])

        #expect(answer.hasPrefix("Edited the agent"), "\(answer)")
        #expect(
            registry.catalog().definition(named: AgentFolderFixture.defaultAgentID)?.name == Self.displayName)
    }

    @Test("add agent and edit agent that name two agents are refused", arguments: ["add agent", "edit agent", "add"])
    func addOrEditWithTwoAgentsIsRefused(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            op, ["id": Self.id, "agent": Self.otherName, "content": Self.agentText])

        #expect(answer == AgentsToolText.conflictingAgentNames(Self.id, Self.otherName, field: "id"))
    }

    @Test("start agent declares the aliases of the table")
    func startAgentDeclaresTheAliasesOfTheTable() throws {
        let name = try #require(StartAgent.parameterMetadata.first { $0.name == AgentsAliases.nameParameter })

        #expect([AgentsAliases.nameParameter] + name.aliases == AgentsAliases.agentNames)
    }

    @Test("an operation on one item declares the aliases of its id from the table", arguments: declaredIDAliases)
    func operationDeclaresTheIDAliasesOfTheTable(_ row: DeclaredAliases) {
        #expect(row.declared == row.table)
    }

    @Test("edit agent takes document and file for path", arguments: ["path", "document", "file"])
    func editAgentTakesThePathAliases(_ key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            "edit agent", ["id": Self.id, key: Self.notesPath, "content": Self.prompt])

        #expect(answer.contains("/\(Self.id)/\(Self.notesPath)`"), "\(answer)")
    }

    @Test("enable and disable agent take each name of the id", arguments: ["id", "name"] + agentIDAliases)
    func switchOperationsTakeEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let disabled = try await fixture.harness.call("disable agent", [key: Self.id])
        let enabled = try await fixture.harness.call("enable agents", [key: Self.id])

        #expect(disabled.hasPrefix("Disabled the agent `\(Self.id)`"), "\(disabled)")
        #expect(enabled.hasPrefix("Enabled the agent `\(Self.id)`"), "\(enabled)")
    }

    @Test("start agent and schedule agent take each name of the id")
    func startAndScheduleTakeEachIDName() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let corrective = AgentsToolText.unknownAgent(Self.unknownName, available: [])

        for key in ["name"] + Self.agentIDAliases {
            let started = try await fixture.harness.call("start agent", [key: Self.unknownName, "prompt": Self.prompt])
            let scheduled = try await fixture.harness.call(
                "schedule agent", [key: Self.unknownName, "schedule": "every 10 minutes", "prompt": Self.prompt])

            #expect(started == corrective, "start agent with \(key)")
            #expect(scheduled == corrective, "schedule agent with \(key)")
        }
    }

    /// `add schedule` is `schedule agent`, thus `name` is the agent there, and
    /// not a name to show as in `add agent`.
    @Test("add schedule takes each name of an agent for its agent", arguments: ["name"] + agentIDAliases)
    func addScheduleTakesEachAgentName(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            "add schedule", [key: Self.unknownName, "schedule": "every 10 minutes", "prompt": Self.prompt])

        #expect(answer == AgentsToolText.unknownAgent(Self.unknownName, available: []))
    }

    @Test("schedule agent takes worker for its agent")
    func scheduleAgentTakesWorker() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            "schedule agent", ["worker": Self.unknownName, "schedule": "every 10 minutes", "prompt": Self.prompt])

        #expect(answer == AgentsToolText.unknownAgent(Self.unknownName, available: []))
    }

    @Test("a write operation takes source and target for layer, and text for content", arguments: layerAliases)
    func writeOperationTakesTheLayerAndContentAliases(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            "add agent", ["id": Self.id, "text": Self.agentText, key: AgentWriteLayer.project.rawValue])

        #expect(answer.hasPrefix("Added the agent `\(Self.id)` to the project layer"), "\(answer)")
    }

    @Test("all gives list, with the singular and the plural of the noun")
    func listAliases() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }
        let agents = try await fixture.harness.call("list agents")
        let schedules = try await fixture.harness.call("list schedules")

        for verb in ["list", "all"] {
            #expect(try await fixture.harness.call("\(verb) agent") == agents, "\(verb) agent")
            #expect(try await fixture.harness.call("\(verb) agents") == agents, "\(verb) agents")
        }
        for verb in ["list", "all"] {
            #expect(try await fixture.harness.call("\(verb) schedule") == schedules, "\(verb) schedule")
            #expect(try await fixture.harness.call("\(verb) schedules") == schedules, "\(verb) schedules")
        }
        #expect(agents.contains(Self.id))
        #expect(schedules == AgentsToolScheduleText.noSchedules)
    }

    @Test("show agent takes each name of the id", arguments: ["id", "name"] + agentIDAliases)
    func showAgentTakesEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call("show agent", [key: Self.id])

        #expect(answer.hasPrefix("id: \(Self.id)\n"), "\(answer)")
    }

    @Test(
        "each verb of a read gives show agent for a call with an id, with the singular and the plural of the noun",
        arguments: ["show agent", "showAgent", "get agent", "read agent", "fetch agent"] + showAgentsForms)
    func showWithAnIDGivesTheAgent(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let byID = try await fixture.harness.call(op, ["id": Self.id])
        let byName = try await fixture.harness.call(op, ["id": " ", "agentName": Self.id])

        #expect(byID.hasPrefix("id: \(Self.id)\n"), "\(byID)")
        #expect(byName == byID, "a blank id does not hide its alias")
    }

    @Test("show agents with no id gives the list", arguments: showAgentsForms)
    func showAgentsWithNoIDGivesTheList(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }
        let list = try await fixture.harness.call("list agents")

        #expect(try await fixture.harness.call(op) == list)
        #expect(try await fixture.harness.call(op, ["id": ""]) == list, "a blank id is no id")
        #expect(try await fixture.harness.call(op, ["name": " ", "agent": ""]) == list, "a blank alias is no id")
        #expect(list.contains(Self.id))
    }

    @Test("show agents with no id keeps the filter of list agents")
    func showAgentsKeepsTheFilter() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call("show agents", ["filter": "^\(Self.unknownName)"])

        #expect(answer == AgentsToolText.noMatchingAgents)
    }

    @Test(
        "show with the singular and no id gives the first page of the list of the noun",
        arguments: [
            ("show agent", "list agents"), ("showAgent", "list agents"), ("get agent", "list agents"),
            ("show schedule", "list schedules"), ("showSchedule", "list schedules"), ("get schedule", "list schedules"),
        ])
    func showWithTheSingularAndNoIDGivesTheFirstPage(op: String, list: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let shown = try await fixture.harness.call(op)
        let listed = try await fixture.harness.call(list)

        #expect(shown == listed)
    }

    @Test(
        "show with the singular and a blank id gives the corrective of the missing id",
        arguments: ["show agent", "showAgent", "get agent", "show schedule", "showSchedule", "get schedule"])
    func showWithTheSingularAndABlankIDNeedsAnID(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(op, ["id": " "])

        #expect(answer == OperationError.missingRequired(["id"]).description)
    }

    @Test("show alone names two operations, thus it runs none", arguments: ["show", "get"])
    func showAloneIsUnknown(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(op, ["id": Self.id, "name": Self.otherName])

        #expect(answer.hasPrefix("Unknown operation."), "\(answer)")
    }

    @Test(
        "show diagnostics gives list diagnostics",
        arguments: ["show diagnostics", "show diagnostic", "get diagnostics", "show_diagnostics", "showDiagnostics"])
    func showDiagnosticsGivesTheList(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(op)

        #expect(answer == "The catalog has no diagnostics.")
    }

    @Test("each operation on one agent takes the plural of the noun")
    func agentOperationsTakeThePlural() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let unknownRun = AgentsToolText.unknownRun(Self.unknownName, ids: [])
        let unknownAgent = AgentsToolText.unknownAgent(Self.unknownName, available: [])
        let harness = fixture.harness

        let added = try await harness.call("add agents", ["id": Self.id, "content": Self.agentText])
        let edited = try await harness.call("edit agents", ["id": Self.id, "content": Self.agentText])
        let removed = try await harness.call("remove agents", ["name": Self.id])
        let started = try await harness.call("start agents", ["name": Self.unknownName, "prompt": Self.prompt])
        let scheduled = try await harness.call(
            "schedule agents", ["name": Self.unknownName, "schedule": "every 10 minutes", "prompt": Self.prompt])
        let checked = try await harness.call("check agents", ["id": Self.unknownName])
        let cancelled = try await harness.call("cancel agents", ["id": Self.unknownName])
        let sent = try await harness.call("send agents", ["id": Self.unknownName, "message": Self.prompt])

        #expect(added.hasPrefix("Added"), "\(added)")
        #expect(edited.hasPrefix("Edited"), "\(edited)")
        #expect(removed.hasPrefix("Moved"), "\(removed)")
        #expect([started, scheduled] == [unknownAgent, unknownAgent])
        #expect([checked, cancelled, sent] == [unknownRun, unknownRun, unknownRun])
    }

    @Test(
        "a write that names two agents is refused, and changes no file",
        arguments: [
            "remove agent", "remove agents", "delete agent", "remove_agent", "removeAgent", "agent remove", "remove",
            "enable agent", "disable agent", "disable agents", "disable_agent", "disable"
        ],
        ["name", "agent"])
    func writeWithTwoAgentsIsRefused(op: String, key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }
        let before = try TemporaryLayer.snapshot(of: [fixture.user, fixture.project])

        let answer = try await fixture.harness.call(op, ["id": Self.id, key: Self.otherName])

        #expect(answer == AgentsToolText.conflictingAgentNames(Self.id, Self.otherName, field: "id"))
        #expect(try TemporaryLayer.snapshot(of: [fixture.user, fixture.project]) == before)
    }

    @Test(
        "schedule agent with a worker and a different agent is refused",
        arguments: ["schedule agent", "schedule agents", "scheduleAgent", "schedule"], ["name", "agent"])
    func scheduleAgentWithTwoAgentsIsRefused(op: String, key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            op,
            [key: Self.id, "worker": Self.otherName, "schedule": "every 10 minutes", "prompt": Self.prompt])

        #expect(answer == AgentsToolText.conflictingAgentNames(Self.id, Self.otherName))
        #expect(try await fixture.harness.call("list schedules") == AgentsToolScheduleText.noSchedules)
    }

    @Test("list agents takes no agent, thus two agent names do not stop it", arguments: ["list agents", "list agent"])
    func listAgentsIgnoresAgentNames(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(op, ["name": Self.unknownName, "agent": Self.otherName])
        let plain = try await fixture.harness.call("list agents")

        #expect(answer == IgnoredKeys.text(plain, ignoring: ["agent", "name"], has: ["filter", "limit", "cursor"]))
    }

    /// The answer names the two keys that the search ignored after the
    /// answer of the search (`OperationTool.call(arguments:)` of Extras).
    @Test(
        "search agents takes no agent, thus two agent names do not stop it",
        arguments: ["search agents", "find agents", "find agent"])
    func searchAgentsIgnoresAgentNames(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            op, ["query": Self.id, "name": Self.unknownName, "agent": Self.otherName])
        let plain = try await fixture.harness.call("search agents", ["query": Self.id])

        #expect(answer == IgnoredKeys.text(plain, ignoring: ["agent", "name"], has: ["query", "limit", "cursor"]))
    }

    // MARK: - The tool: the id of a run

    @Test("an alias of the id of an agent that can also name a run is never a name of a run", arguments: runIDAliases)
    func anAgentNameGivesTheUnknownRunCorrective(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let corrective = AgentsToolText.unknownRun(Self.unknownName, ids: [])

        let checked = try await fixture.harness.call("check agent", [key: Self.unknownName])
        let cancelled = try await fixture.harness.call("cancel agent", [key: Self.unknownName])
        let sent = try await fixture.harness.call("send agent", [key: Self.unknownName, "message": Self.prompt])

        #expect([checked, cancelled, sent] == [corrective, corrective, corrective])
    }

    @Test(
        "a name that only an agent has is not the id of a run: check agent gives each run, cancel and send ask for the id",
        arguments: agentOnlyAliases)
    func anAgentOnlyNameIsNotTheIDOfARun(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let missingID = "Missing required parameter(s): id."

        let checked = try await fixture.harness.call("check agent", [key: Self.unknownName])
        let cancelled = try await fixture.harness.call("cancel agent", [key: Self.unknownName])
        let sent = try await fixture.harness.call("send agent", [key: Self.unknownName, "message": Self.prompt])

        // A call that runs names the key that it ignored; a call that a missing id stops does not run.
        #expect(
            [checked, cancelled, sent] == [
                IgnoredKeys.text(AgentsToolText.noRuns, ignoring: [key], has: ["id"]), missingID, missingID
            ])
    }

    @Test(
        "the id of a run with the same value in an alias, or with the name of an agent, acts on the id",
        arguments: [(["name"] + agentOnlyAliases).map { ($0, otherName) }, runIDAliases.map { ($0, unknownName) }]
            .joined().map { $0 })
    func theRunIDWinsOverAnAgentName(_ key: String, value: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let corrective = AgentsToolText.unknownRun(Self.unknownName, ids: [])
        let fields = ["id": Self.unknownName, key: value]
        // An alias of the id of a run with the same value is the id; any other key is ignored.
        let ignored = Self.runIDAliases.contains(key) ? [] : [key]

        let checked = try await fixture.harness.call("check agent", fields)
        let cancelled = try await fixture.harness.call("cancel agent", fields)
        let sent = try await fixture.harness.call(
            "send agent", fields.merging(["message": Self.prompt]) { given, _ in given })

        #expect(
            [checked, cancelled, sent] == [
                Self.answer(corrective, ignoring: ignored, has: ["id"]),
                Self.answer(corrective, ignoring: ignored, has: ["id"]),
                Self.answer(corrective, ignoring: ignored, has: ["id", "message"]),
            ])
    }

    /// The answer of a call that ignored `keys`: the text answer, with the note of the ignored keys when there is one.
    ///
    /// - Parameters:
    ///   - answer: The text answer with no ignored key.
    ///   - keys: The ignored keys, sorted, or none.
    ///   - parameters: The parameters of the operation, in their declared order.
    /// - Returns: The whole answer.
    private static func answer(_ answer: String, ignoring keys: [String], has parameters: [String]) -> String {
        keys.isEmpty ? answer : IgnoredKeys.text(answer, ignoring: keys, has: parameters)
    }

    @Test("check agent with only a name gives each run of the caller")
    func checkAgentIgnoresName() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.call("check agent", ["name": Self.unknownName])

        #expect(answer == IgnoredKeys.text(AgentsToolText.noRuns, ignoring: ["name"], has: ["id"]))
    }

    // MARK: - The tool: schedules

    @Test("each operation on one schedule takes each name of the id, and the plural of the noun")
    func scheduleOperationsTakeEachIDName() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let corrective = AgentsToolScheduleText.unknownSchedule(Self.unknownName)

        for verb in ["show", "get", "read", "fetch", "pause", "resume", "start", "run", "cancel", "stop"] {
            for key in ["id"] + Self.scheduleIDAliases {
                let answer = try await fixture.harness.call("\(verb) schedule", [key: Self.unknownName])
                #expect(answer == corrective, "\(verb) schedule with \(key)")
            }
            let plural = try await fixture.harness.call("\(verb) schedules", ["id": Self.unknownName])
            #expect(plural == corrective, "\(verb) schedules")
        }
    }

    @Test("a name does not hide the taskID of a schedule")
    func taskIDComesBeforeName() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(
            "get schedule", ["name": Self.otherName, "taskID": Self.unknownName])

        #expect(answer == AgentsToolScheduleText.unknownSchedule(Self.unknownName))
    }

    @Test("edit schedule takes each name of the id that is not the name of one of its fields")
    func editScheduleTakesEachIDName() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let corrective = AgentsToolScheduleText.unknownSchedule(Self.unknownName)

        for key in ["id"] + Self.scheduleIDAliases where !["schedule", "task"].contains(key) {
            let answer = try await fixture.harness.call(
                "edit schedule", [key: Self.unknownName, "schedule": "every 10 minutes", "task": Self.prompt])
            #expect(answer == corrective, "edit schedule with \(key)")
        }
    }

    @Test("schedule agent and edit schedule have the same names for the prompt")
    func thePromptHasOneSetOfNames() throws {
        let prompt = try #require(ScheduleAgent.parameterMetadata.first { $0.name == "prompt" })

        #expect(prompt.aliases == AgentsAliases.schedule.parameters["prompt"])
    }

    @Test("edit alone names two operations, thus it runs none", arguments: ["edit", "update"])
    func editAloneIsUnknown(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(op, ["id": Self.id, "content": Self.agentText])

        #expect(answer.hasPrefix("Unknown operation."), "\(answer)")
    }

    // MARK: - The endpoint: root fields

    /// Each alias of `agents` gives the list.
    @Test(arguments: ["listAgents", "allAgents"])
    func aliasOfAgentsGivesTheList(_ alias: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run("{ \(alias) { items { id } } }")

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.pageItems(alias).map { $0["id"] as? String } == [Self.id])
    }

    /// `findAgents` is a name of the search `searchAgents`, not of the list:
    /// `find` is the search verb of the catalog contract.
    @Test func findAgentsIsTheSearch() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run("{ findAgents(query: \"^\(Self.id)\", first: 1) { items { item { id } } } }")

        #expect(try reply.pageItems("findAgents").map { ($0["item"] as? [String: Any])?["id"] as? String } == [Self.id])
    }

    /// `findAgent` in the singular is not a name of `agent`: `find` is a name
    /// of the search only.
    @Test func findAgentIsNotTheAgent() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run("{ findAgent(id: \"\(Self.id)\") { id } }")

        #expect(!reply.codes.isEmpty, "\(reply.text)")
    }

    /// Each alias of `agent` gives one agent.
    @Test(arguments: ["getAgent", "showAgent"])
    func aliasOfAgentGivesOneAgent(_ alias: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run("{ \(alias)(id: \"\(Self.id)\") { id } }")

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object(alias)["id"] as? String == Self.id)
    }

    /// `listDiagnostics` gives the diagnostics.
    @Test func listDiagnosticsGivesTheDiagnostics() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run("{ listDiagnostics { items { code } } }")

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.pageItems("listDiagnostics").isEmpty)
    }

    /// `createAgent`, `editAgent` and `deleteAgent` give the three mutations.
    @Test func aliasesOfTheMutationsWrite() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        for (alias, fields) in [
            ("createAgent", ", description: \"\(AgentFolderFixture.description)\""), ("editAgent", ""),
            ("deleteAgent", "")
        ] {
            let reply = try await fixture.run("mutation { \(alias)(input: {id: \"\(Self.id)\"\(fields)}) { id } }")

            #expect(reply.codes.isEmpty, "\(reply.text)")
            #expect(try reply.object(alias)["id"] as? String == Self.id)
        }
    }

    // MARK: - The endpoint: arguments and input fields

    /// `agent(id:)` takes each name of the id, and `name`.
    @Test(arguments: ["name"] + agentIDAliases)
    func agentQueryTakesEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run("{ agent(\(key): \"\(Self.id)\") { id } }")

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("agent")["id"] as? String == Self.id)
    }

    /// Each input takes each name of the id.
    @Test(arguments: agentIDAliases)
    func inputsTakeEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        for (mutation, fields) in [
            ("addAgent", ", description: \"\(AgentFolderFixture.description)\""), ("updateAgent", ""),
            ("removeAgent", "")
        ] {
            let reply = try await fixture.run("mutation { \(mutation)(input: {\(key): \"\(Self.id)\"\(fields)}) { id } }")

            #expect(reply.codes.isEmpty, "\(reply.text)")
            #expect(try reply.object(mutation)["id"] as? String == Self.id)
        }
    }

    /// The input of `removeAgent` has no display name, thus it takes `name`
    /// for the id.
    @Test func removeAgentTakesName() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run("mutation { removeAgent(input: {name: \"\(Self.id)\"}) { id } }")

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("removeAgent")["id"] as? String == Self.id)
    }

    /// `name` is the display name in the input of `updateAgent`, next to an
    /// alias of the id.
    @Test func nameIsTheDisplayNameInUpdateAgent() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        try fixture.user.write(Self.agentText, at: AgentDocumentPath.documentName)
        try await fixture.harness.runHarness.registry.reload()

        let reply = try await fixture.run(
            """
            mutation { updateAgent(input: {agentName: "\(AgentFolderFixture.defaultAgentID)", \
            name: "\(Self.displayName)"}) { id name } }
            """)

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("updateAgent")["id"] as? String == AgentFolderFixture.defaultAgentID)
        #expect(try reply.object("updateAgent")["name"] as? String == Self.displayName)
    }

    /// `name` is not an alias of `id` in the inputs that have a display name.
    @Test(arguments: [("AddAgentInput", "Mutation.addAgent"), ("UpdateAgentInput", "Mutation.updateAgent")])
    func nameIsNotAnIDWhereItIsTheDisplayName(type: String, coordinate: String) {
        let aliases = AgentsGraph.rules.aliases.aliases(of: "id", in: .inputField(type: type, coordinate: coordinate))

        #expect(!aliases.contains("name"))
    }

    /// The input of a mutation takes `source` and `target` for `layer`.
    @Test(arguments: layerAliases)
    func inputTakesTheLayerAliases(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let reply = try await fixture.run(
            """
            mutation { addAgent(input: {id: "\(Self.id)", description: "\(AgentFolderFixture.description)", \
            \(key): PROJECT}) { layer { name } } }
            """)
        let layer = try #require(try reply.object("addAgent")["layer"] as? [String: Any])

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(layer["name"] as? String == "PROJECT")
    }

    /// In the inputs of a schedule, each name of an agent names the `agent`,
    /// and never the `id`.
    @Test(arguments: [("AddScheduleInput", "Mutation.addSchedule"), ("UpdateScheduleInput", "Mutation.updateSchedule")])
    func anAgentNameNamesTheAgentOfASchedule(type: String, coordinate: String) {
        let aliases = AgentsGraph.rules.aliases
        let scope = AliasScope.inputField(type: type, coordinate: coordinate)
        let names = Set(Self.agentIDAliases).subtracting(["agent", "agent_name", "subagent_type"])

        #expect(names.isSubset(of: aliases.aliases(of: "agent", in: scope)))
        #expect(names.isDisjoint(with: aliases.aliases(of: "id", in: scope)))
    }

    /// `name` and `scheduleName` name the `id` in the input of
    /// `updateSchedule`. The input of `addSchedule` has no `id`, thus they
    /// name the `agent` and the `title` there.
    @Test func theNamesOfAScheduleInput() {
        let aliases = AgentsGraph.rules.aliases
        let add = AliasScope.inputField(type: "AddScheduleInput", coordinate: "Mutation.addSchedule")
        let update = AliasScope.inputField(type: "UpdateScheduleInput", coordinate: "Mutation.updateSchedule")

        #expect(aliases.aliases(of: "agent", in: add).contains("name"))
        #expect(aliases.aliases(of: "title", in: add).contains("scheduleName"))
        #expect(Set(aliases.aliases(of: "id", in: update)).isSuperset(of: ["name", "scheduleName"]))
        #expect(!aliases.aliases(of: "agent", in: update).contains("name"))
        #expect(!aliases.aliases(of: "title", in: update).contains("scheduleName"))
        #expect(!aliases.aliases(of: "id", in: update).contains("task"))
    }

    /// The inputs of `addAgent` and `updateAgent` take `text` for `content`,
    /// and the input of `updateAgent` takes `document` and `file` for `path`.
    @Test func inputsTakeTheContentAndPathAliases() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let added = try await AgentsGraphFixture.run(
            "mutation($text: String) { addAgent(input: {id: \"\(Self.id)\", text: $text}) { id } }",
            variables: ["text": .string(Self.agentText)], on: try fixture.harness.runHarness.registry.agentsGraph())
        #expect(added.codes.isEmpty, "\(added.text)")

        for key in ["path", "document", "file"] {
            let reply = try await fixture.run(
                """
                mutation { updateAgent(input: {id: "\(Self.id)", \(key): "\(key).md", text: "\(Self.prompt)"}) { id } }
                """)

            #expect(reply.codes.isEmpty, "\(reply.text)")
        }
        for key in ["path", "document", "file"] {
            let file = AgentFolderFixture.documentPath(of: Self.id)
                .replacingOccurrences(of: AgentDocumentPath.documentName, with: "\(key).md")
            #expect(try fixture.user.text(at: file) == Self.prompt)
        }
    }

    // MARK: - The endpoint: the fields of the agents

    /// `changes` has only the aliases of the agents, and takes `since` for
    /// `after`. The suite `AgentsGraphChangesTests` runs the subscription.
    @Test func changesHasOnlyTheAliasesOfTheAgents() {
        let aliases = AgentsGraph.rules.aliases

        #expect(aliases.aliases(of: "changes", in: .selection(type: "Subscription")) == ["agentChanges", "agentsChanges"])
        #expect(aliases.aliases(of: "after", in: .argument(coordinate: "Subscription.changes")) == ["since"])
    }

    /// The table of the schedules adds no alias to a field of the agents.
    @Test(arguments: ["Query.diagnostics", "Query.cursor", "Subscription.changes"])
    func schedulesAddNoNameToTheFieldsOfTheAgents(_ coordinate: String) {
        let aliases = AgentsGraph.rules.aliases.aliases(of: "id", in: .argument(coordinate: coordinate))

        #expect(Set(aliases).isDisjoint(with: Self.scheduleIDAliases))
    }
}

/// An `agents` tool and the endpoint of its registry, over a
/// `user < project` stack in temporary folders.
private struct ToolFixture {
    /// The user layer.
    let user: TemporaryLayer

    /// The project layer.
    let project: TemporaryLayer

    /// The tool and its runner.
    let harness: AgentsToolHarness

    /// Makes the two layers, and a tool over a loaded registry of them. The
    /// registry does not watch its layers.
    ///
    /// - Parameter ids: The ids of the agents of the user layer. The default
    ///   is none.
    /// - Returns: The fixture. The test deletes it.
    /// - Throws: The error of the file system, or of the harness.
    static func make(holding ids: [String] = []) async throws -> ToolFixture {
        let user = try AgentsGraphTests.makeLayer(ids: ids)
        let project = try TemporaryLayer.makeEmpty()
        do {
            let harness = try await AgentsToolHarness.make(
                registry: AgentRegistry(layers: [user.userLayer, project.layer], watch: false))
            return ToolFixture(user: user, project: project, harness: harness)
        } catch {
            try? user.delete()
            try? project.delete()
            throw error
        }
    }

    /// Runs one document against the endpoint of the registry of the tool.
    ///
    /// - Parameter document: The GraphQL document.
    /// - Returns: The parsed response.
    /// - Throws: The fault of the endpoint.
    func run(_ document: String) async throws -> GraphQLReply {
        try await AgentsGraphFixture.run(document, on: try harness.runHarness.registry.agentsGraph())
    }

    /// Deletes the folders of the fixture.
    func delete() {
        try? harness.delete()
        try? user.delete()
        try? project.delete()
    }
}
