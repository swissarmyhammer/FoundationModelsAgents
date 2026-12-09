import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Operations
import Testing

/// Pins the alias table of the noun `agent`: each alias resolves in the
/// `agents` tool and in the `agents` endpoint (D250, D251). The noun
/// `schedule` is in the `schedules` tool (`SchedulesToolAliasTests`).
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

    /// The answer of a call on a run with the id ``unknownName``, for a
    /// caller with no run.
    private static let unknownRunAnswer = AgentWorkRefusal.notFound(
        AgentsToolText.unknownRun(unknownName, ids: [])
    ).toolAnswer

    /// The answer of a start of the agent ``unknownName``, for a caller that
    /// can start no agent.
    private static let unknownAgentAnswer = AgentWorkRefusal.notFound(
        AgentsToolText.unknownAgent(unknownName, available: [])
    ).toolAnswer

    /// The answer of a call that gives ``id`` and ``otherName`` as two names
    /// of the `id` field.
    private static let conflictingAnswer = ConflictingNamesAnswer.of(id, otherName, field: "id")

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

    /// The operations on one agent that declare a list of ``AgentsAliases``
    /// on their `id`.
    static let declaredIDAliases: [DeclaredAliases] =
        [
            AnyOperation(ShowAgent.self), AnyOperation(TrashAgent.self), AnyOperation(RestoreAgent.self),
            AnyOperation(EnableAgent.self), AnyOperation(DisableAgent.self)
        ].map { DeclaredAliases($0, parameter: "id", table: AgentsAliases.idNamesWithNoDisplayName) }

    // MARK: - The tool: agents

    @Test("add, edit and remove agent take each name of the id", arguments: ["id"] + agentIDAliases)
    func writeOperationsTakeEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let added = try await fixture.harness.perform("add agent", [key: Self.id, "content": Self.agentText])
        let edited = try await fixture.harness.perform("edit agent", [key: Self.id, "content": Self.agentText])
        let removed = try await fixture.harness.perform("remove agent", [key: Self.id])

        #expect(added.hasPrefix("Added the agent `\(Self.id)`"), "\(added)")
        #expect(edited.hasPrefix("Edited the agent `\(Self.id)`"), "\(edited)")
        #expect(removed.hasPrefix("Moved the agent `\(Self.id)`"), "\(removed)")
    }

    @Test("remove agent takes name for the id")
    func removeAgentOperationTakesName() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform("remove agent", ["name": Self.id])

        #expect(answer.hasPrefix("Moved the agent `\(Self.id)`"), "\(answer)")
    }

    @Test(
        "add agent and edit agent with a name and no id ask for the id, and change no file",
        arguments: ["add agent", "edit agent", "create agents", "update_agent"])
    func nameIsNotTheIDOfAnAddOrAnEdit(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: op.hasPrefix("e") || op.hasPrefix("u") ? [Self.id] : [])
        defer { fixture.delete() }
        let before = try TemporaryLayer.snapshot(of: [fixture.user, fixture.project])

        let answer = try await fixture.harness.perform(op, ["name": Self.id, "description": Self.prompt])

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

        _ = try await fixture.harness.perform("edit agent", [key: AgentFolderFixture.defaultAgentID, "description": Self.prompt])
        let definition = try #require(registry.catalog().definition(named: AgentFolderFixture.defaultAgentID))

        #expect(definition.description == Self.prompt)
        #expect(definition.name == Self.displayName)
    }

    @Test("add agent with an alias of the id and no name shows the id", arguments: agentIDAliases)
    func addWithAnIDAliasShowsTheID(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform("add agent", [key: Self.id, "description": Self.prompt])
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

        let answer = try await fixture.harness.perform("edit agent", ["agentName": AgentFolderFixture.defaultAgentID, "name": Self.displayName])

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

        #expect(answer == Self.conflictingAnswer)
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

        let answer = try await fixture.harness.perform("edit agent", ["id": Self.id, key: Self.notesPath, "content": Self.prompt])

        #expect(answer.contains("/\(Self.id)/\(Self.notesPath)`"), "\(answer)")
    }

    @Test("enable and disable agent take each name of the id", arguments: ["id", "name"] + agentIDAliases)
    func switchOperationsTakeEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let disabled = try await fixture.harness.perform("disable agent", [key: Self.id])
        let enabled = try await fixture.harness.perform("enable agents", [key: Self.id])

        #expect(disabled.hasPrefix("Disabled the agent `\(Self.id)`"), "\(disabled)")
        #expect(enabled.hasPrefix("Enabled the agent `\(Self.id)`"), "\(enabled)")
    }

    @Test("start agent takes each name of the id")
    func startTakesEachIDName() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let corrective = Self.unknownAgentAnswer

        for key in ["name"] + Self.agentIDAliases {
            let started = try await fixture.harness.call("start agent", [key: Self.unknownName, "prompt": Self.prompt])

            #expect(started == corrective, "start agent with \(key)")
        }
    }

    @Test("a write operation takes source and target for layer, and text for content", arguments: layerAliases)
    func writeOperationTakesTheLayerAndContentAliases(_ key: String) async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform("add agent", ["id": Self.id, "text": Self.agentText, key: AgentWriteLayer.project.rawValue])

        #expect(answer.hasPrefix("Added the agent `\(Self.id)` to the project layer"), "\(answer)")
    }

    @Test("all gives list, with the singular and the plural of the noun")
    func listAliases() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }
        let agents = try await fixture.harness.perform("list agents")

        for verb in ["list", "all"] {
            #expect(try await fixture.harness.perform("\(verb) agent") == agents, "\(verb) agent")
            #expect(try await fixture.harness.perform("\(verb) agents") == agents, "\(verb) agents")
        }
        #expect(agents.contains(Self.id))
    }

    @Test("show agent takes each name of the id", arguments: ["id", "name"] + agentIDAliases)
    func showAgentTakesEachIDName(_ key: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform("show agent", [key: Self.id])

        #expect(answer.hasPrefix("id: \(Self.id)\n"), "\(answer)")
    }

    @Test(
        "each verb of a read gives show agent for a call with an id, with the singular and the plural of the noun",
        arguments: ["show agent", "showAgent", "get agent", "read agent", "fetch agent"] + showAgentsForms)
    func showWithAnIDGivesTheAgent(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let byID = try await fixture.harness.perform(op, ["id": Self.id])
        let byName = try await fixture.harness.perform(op, ["id": " ", "agentName": Self.id])

        #expect(byID.hasPrefix("id: \(Self.id)\n"), "\(byID)")
        #expect(byName == byID, "a blank id does not hide its alias")
    }

    @Test("show agents with no id gives the list", arguments: showAgentsForms)
    func showAgentsWithNoIDGivesTheList(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }
        let list = try await fixture.harness.perform("list agents")

        #expect(try await fixture.harness.perform(op) == list)
        #expect(try await fixture.harness.perform(op, ["id": ""]) == list, "a blank id is no id")
        #expect(try await fixture.harness.perform(op, ["name": " ", "agent": ""]) == list, "a blank alias is no id")
        #expect(list.contains(Self.id))
    }

    @Test("show agents with no id keeps the filter of list agents")
    func showAgentsKeepsTheFilter() async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform("show agents", ["filter": "^\(Self.unknownName)"])

        #expect(answer == AgentsToolText.noMatchingAgents)
    }

    @Test(
        "show with the singular and no id gives the first page of the list of the noun",
        arguments: [("show agent", "list agents"), ("showAgent", "list agents"), ("get agent", "list agents")])
    func showWithTheSingularAndNoIDGivesTheFirstPage(op: String, list: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let shown = try await fixture.harness.perform(op)
        let listed = try await fixture.harness.perform(list)

        #expect(shown == listed)
    }

    @Test(
        "show with the singular and a blank id gives the corrective of the missing id",
        arguments: ["show agent", "showAgent", "get agent"])
    func showWithTheSingularAndABlankIDNeedsAnID(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform(op, ["id": " "])

        #expect(answer == OperationError.missingRequired(["id"]).toolAnswer)
    }

    @Test("show alone is show agent, thus a call that names two agents is refused", arguments: ["show", "get"])
    func showAloneIsShowAgent(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.call(op, ["id": Self.id, "name": Self.otherName])

        #expect(answer == Self.conflictingAnswer)
    }

    @Test(
        "show diagnostics gives list diagnostics",
        arguments: ["show diagnostics", "show diagnostic", "get diagnostics", "show_diagnostics", "showDiagnostics"])
    func showDiagnosticsGivesTheList(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform(op)

        #expect(answer == "The catalog has no diagnostics.")
    }

    @Test("each operation on one agent takes the plural of the noun")
    func agentOperationsTakeThePlural() async throws {
        let fixture = try await ToolFixture.make()
        defer { fixture.delete() }
        let unknownRun = Self.unknownRunAnswer
        let unknownAgent = Self.unknownAgentAnswer
        let harness = fixture.harness

        let added = try await harness.perform("add agents", ["id": Self.id, "content": Self.agentText])
        let edited = try await harness.perform("edit agents", ["id": Self.id, "content": Self.agentText])
        let removed = try await harness.perform("remove agents", ["name": Self.id])
        let started = try await harness.call("start agents", ["name": Self.unknownName, "prompt": Self.prompt])
        let checked = try await harness.call("check agents", ["id": Self.unknownName])
        let cancelled = try await harness.call("cancel agents", ["id": Self.unknownName])
        let sent = try await harness.call("send agents", ["id": Self.unknownName, "message": Self.prompt])

        #expect(added.hasPrefix("Added"), "\(added)")
        #expect(edited.hasPrefix("Edited"), "\(edited)")
        #expect(removed.hasPrefix("Moved"), "\(removed)")
        #expect(started == unknownAgent)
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

        #expect(answer == Self.conflictingAnswer)
        #expect(try TemporaryLayer.snapshot(of: [fixture.user, fixture.project]) == before)
    }

    @Test("list agents takes no agent, thus two agent names do not stop it", arguments: ["list agents", "list agent"])
    func listAgentsIgnoresAgentNames(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform(op, ["name": Self.unknownName, "agent": Self.otherName])
        let plain = try await fixture.harness.perform("list agents")

        #expect(answer == plain)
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
        let corrective = Self.unknownRunAnswer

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
        let corrective = Self.unknownRunAnswer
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

    @Test("edit alone is edit agent", arguments: ["edit", "update"])
    func editAloneIsEditAgent(op: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform(op, ["id": Self.id, "content": Self.agentText])

        #expect(answer.hasPrefix("Edited"), "\(answer)")
    }

    // MARK: - The endpoint: a strict document

    /// The aliases of the tool are not names of the endpoint: the endpoint
    /// rewrites no name. A root field, an argument or an `input` field that
    /// the endpoint took before fails validation, and the correction offers
    /// the real name.
    @Test(
        "a name of the tool that the endpoint took before fails with a correction that offers the real name",
        arguments: [
            ("{ listAgents { items { id } } }", "agents"),
            ("{ allAgents { items { id } } }", "agents"),
            ("{ findAgents(query: \"\(id)\") { items { item { id } } } }", "searchAgents"),
            ("{ getAgent(id: \"\(id)\") { id } }", "agent"),
            ("{ listDiagnostics { items { code } } }", "diagnostics"),
            ("{ agent(name: \"\(id)\") { id } }", "id"),
            ("mutation { createAgent(input: {id: \"\(id)\"}) { id } }", "addAgent"),
            ("mutation { removeAgent(input: {id: \"\(id)\"}) { id } }", "trashAgent"),
            ("mutation { addAgent(input: {id: \"\(id)\", text: \"x\"}) { id } }", "content"),
            ("mutation { addAgent(input: {id: \"\(id)\", source: PROJECT}) { id } }", "layer"),
            ("mutation { updateAgent(input: {id: \"\(id)\", document: \"x.md\"}) { id } }", "path")
        ])
    func anEndpointAliasFailsWithACorrection(document: String, realName: String) async throws {
        let fixture = try await ToolFixture.make(holding: [Self.id])
        defer { fixture.delete() }

        let reply = try await fixture.run(document)

        #expect(reply.refusesWrongName(offering: realName), "\(reply.text)")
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
                registry: AgentRegistry(layers: [user.userLayer, project.layer], watchService: nil))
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
