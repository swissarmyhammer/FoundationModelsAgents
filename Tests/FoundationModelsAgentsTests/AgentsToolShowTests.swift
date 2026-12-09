@testable import FoundationModelsAgents
import Testing

/// Pins the `show agent` operation of the `agents` tool (D251): the fields of
/// one agent of the catalog, also of an agent that the tool cannot start, and
/// the `NOT_FOUND` corrective.
///
/// `AgentsAliasesTests` pins the aliases of the verb and of the `id`, and
/// `AgentsToolSelfRuleTests` pins the agent of the run.
@Suite("Agents tool show agent")
struct AgentsToolShowTests {
    /// The op of the operation.
    private static let operation = "show agent"

    /// The id of the agent that the tests show.
    private static let id = AgentFolderFixture.helperID

    /// An id that no agent has.
    private static let unknownID = "nobody"

    /// The body of ``fullText``: more than one line, with a template tag that
    /// the answer does not render.
    private static let body = "First line.\n\n{{ project }} is not rendered."

    /// The text of an `AGENT.md` with each key that the answer gives.
    private static let fullText = """
        ---
        name: \(AgentFolderFixture.displayName)
        description: \(AgentFolderFixture.description)
        model: flash
        color: blue
        ---
        \(body)
        """

    /// Makes a tool over one project layer, calls `show agent`, and deletes
    /// the folders.
    ///
    /// - Parameters:
    ///   - files: The text of each file of the layer, by its path.
    ///   - fields: The fields of the call.
    ///   - allowedNames: The names of `Agent(a, b)`, or `nil` for each agent.
    ///   - check: Gets the answer, the catalog and the layer.
    /// - Throws: The error of the file system, of the harness, or of `check`.
    private static func show(
        in files: [String: String], _ fields: [String: String], allowedNames: [String]? = nil,
        check: (String, AgentCatalog, TemporaryLayer) throws -> Void
    ) async throws {
        let layer = try TemporaryLayer.make(holding: files)
        defer { try? layer.delete() }
        let harness = try await AgentsToolHarness.make(
            registry: AgentRegistry(layers: [layer.layer]), allowedNames: allowedNames)
        defer { try? harness.delete() }

        let answer = try await harness.call(operation, fields)

        try check(answer, harness.runHarness.registry.catalog(), layer)
    }

    @Test("the answer has each field of the agent, and the body last")
    func theAnswerHasEachField() async throws {
        let path = AgentDocumentPath.of(Self.id)
        try await Self.show(in: [path: Self.fullText], ["id": Self.id]) { answer, catalog, layer in
            let definition = try #require(catalog.definition(named: Self.id))

            #expect(
                answer == """
                    id: \(Self.id)
                    name: \(AgentFolderFixture.displayName)
                    description: \(AgentFolderFixture.description)
                    model: flash
                    color: blue
                    path: \(layer.root.appendingPathComponent(path).path)
                    layer: project (root: \(layer.root.path))
                    enabled: true
                    diagnostics:
                    \(AgentsToolText.diagnosticsListing(of: catalog.diagnostics))
                    body:
                    \(definition.body)
                    """)
            #expect(definition.body.contains(Self.body))
            #expect(!catalog.diagnostics.isEmpty, "the display name is not the id, thus the file has a warning")
        }
    }

    @Test("an absent key has no line, and the diagnostics have the lines of list diagnostics")
    func anAbsentKeyHasNoLine() async throws {
        let files = [AgentDocumentPath.of(Self.id): AgentsGraphDiagnosticTests.undescribedAgent]
        try await Self.show(in: files, ["id": Self.id]) { answer, catalog, _ in
            let lines = answer.split(separator: "\n")

            #expect(!lines.contains { $0.hasPrefix("description:") })
            #expect(!lines.contains { $0.hasPrefix("color:") })
            #expect(answer.contains("diagnostics:\n\(AgentsToolText.diagnosticsListing(of: catalog.diagnostics))\nbody:\n"))
            #expect(lines.contains { $0.hasPrefix("- WARNING MISSING_DESCRIPTION: ") })
        }
    }

    @Test("the diagnostics of another agent are not in the answer")
    func onlyTheDiagnosticsOfTheAgent() async throws {
        let files = [
            AgentDocumentPath.of(Self.id): AgentFolderFixture.agentText(name: Self.id),
            AgentDocumentPath.of("other"): AgentsGraphDiagnosticTests.undescribedAgent
        ]
        try await Self.show(in: files, ["id": Self.id]) { answer, catalog, _ in
            #expect(!catalog.diagnostics.isEmpty)
            #expect(answer.contains("\ndiagnostics: none\nbody:\n"), "\(answer)")
        }
    }

    @Test("show agent gives an agent that is off, with enabled: false")
    func aDisabledAgentShows() async throws {
        let text = "---\nname: \(Self.id)\ndescription: Off.\nenabled: false\n---\nBody.\n"
        try await Self.show(in: [AgentDocumentPath.of(Self.id): text], ["id": Self.id]) { answer, _, _ in
            #expect(answer.contains("\nenabled: false\n"), "\(answer)")
            #expect(answer.contains("\n- ADVISORY DISABLED_AGENT: "), "\(answer)")
        }
    }

    @Test("show agent gives the default agent")
    func theDefaultAgentShows() async throws {
        let id = AgentFolderFixture.defaultAgentID
        let files = [AgentDocumentPath.of(id): AgentFolderFixture.agentText(name: id)]
        try await Self.show(in: files, ["id": id]) { answer, _, _ in
            #expect(answer.hasPrefix("id: \(id)\n"), "\(answer)")
        }
    }

    @Test("the names of Agent(a, b) do not limit show agent")
    func theAllowedNamesDoNotLimitTheOperation() async throws {
        let files = [AgentDocumentPath.of(Self.id): AgentFolderFixture.agentText(name: Self.id)]
        try await Self.show(in: files, ["id": Self.id], allowedNames: ["other"]) { answer, _, _ in
            #expect(answer.hasPrefix("id: \(Self.id)\n"), "\(answer)")
        }
    }

    @Test("an id that no agent has gives NOT_FOUND with each id of the catalog, also of an agent that is off")
    func anUnknownIDIsNotFound() async throws {
        let files = [
            AgentDocumentPath.of(Self.id): AgentFolderFixture.agentText(name: Self.id),
            AgentDocumentPath.of("off"): "---\nenabled: false\n---\n"
        ]
        try await Self.show(in: files, ["id": Self.unknownID]) { answer, _, _ in
            #expect(ToolErrorAnswer(answer)?.code == "NOT_FOUND")
            #expect(
                ToolErrorAnswer(answer)?.correction
                    == "No agent has the id nobody. The ids of the agents are: helper, off.")
        }
    }

    @Test("an empty catalog gives NOT_FOUND, and says that there are no agents")
    func anEmptyCatalogIsNotFound() async throws {
        try await Self.show(in: [:], ["id": Self.unknownID]) { answer, _, _ in
            #expect(ToolErrorAnswer(answer)?.code == "NOT_FOUND")
            #expect(ToolErrorAnswer(answer)?.correction == "No agent has the id nobody. No agents are available.")
        }
    }

    @Test("a call that names two agents is refused, by each form of the op", arguments: [
        "show agent", "show agents", "get agent", "get agents", "show_agent", "agent show", "showAgent", "showAgents"
    ])
    func twoAgentsAreRefused(_ operation: String) async throws {
        let (harness, layer) = try await AgentsToolHarness.makeEmpty()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        let idAndName = try await harness.call(operation, ["id": Self.id, "name": Self.unknownID])
        let nameAndAgent = try await harness.call(operation, ["name": Self.id, "agent": Self.unknownID])

        let corrective = AgentsToolRefusal.invalid(
            AgentsToolText.conflictingAgentNames(Self.id, Self.unknownID, field: "id")
        ).toolAnswer
        #expect(
            ToolErrorAnswer(corrective)?.correction
                == "The call names two agents, helper and nobody. Give the agent one time, in the id field.")
        #expect(idAndName == corrective)
        #expect(nameAndAgent == corrective)
    }

    @Test("the id of a run and the name of an agent are not a conflict in check agent")
    func checkAgentKeepsItsRunID() async throws {
        let (harness, layer) = try await AgentsToolHarness.makeEmpty()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        let answer = try await harness.call("check agent", ["id": Self.unknownID, "name": Self.id])

        #expect(
            answer == IgnoredKeys.text(
                AgentWorkRefusal.notFound(AgentsToolText.unknownRun(Self.unknownID, ids: [])).toolAnswer,
                ignoring: ["name"], has: ["id"]))
    }
}
