@testable import FoundationModelsAgents
import Testing

/// Pins the `list diagnostics` operation of the `agents` tool (D251): one
/// line for each diagnostic of the catalog, with the severity names of the
/// catalog contract, the id of the agent, and the file.
@Suite("Agents tool diagnostics")
struct AgentsToolDiagnosticsTests {
    /// The op of the operation.
    private static let operation = "list diagnostics"

    /// The text of an `AGENT.md` with no frontmatter: the agent does not
    /// load.
    private static let noFrontmatterText = "No frontmatter here."

    @Test("the line of an agent that does not load has the severity ERROR, the code, the message, the id and the file")
    func anAgentThatDoesNotLoadGivesOneErrorLine() async throws {
        let path = AgentFolderFixture.documentPath(of: AgentFolderFixture.helperID)
        let layer = try TemporaryLayer.make(holding: [path: Self.noFrontmatterText])
        defer { try? layer.delete() }
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }

        let answer = try await harness.call(Self.operation)
        let diagnostic = try #require(harness.runHarness.registry.catalog().diagnostics.first)

        #expect(
            answer == "- ERROR NO_FRONTMATTER: \(diagnostic.message) "
                + "(agent `\(AgentFolderFixture.helperID)`, file `\(layer.root.appendingPathComponent(path).path)`)")
    }

    /// Bodies with a syntax error in their template, with a part of the cause.
    static let brokenBodies = [
        ("{% if tools %}Use the tools.", "endif"),
        ("{% unknown %}", "unknown"),
        ("Do this: $ARGUMENTS {% for item in list %}", "endfor")
    ]

    @Test("a body whose template does not parse gives FAILED_RENDER with the cause", arguments: brokenBodies)
    func aBrokenBodyGivesOneErrorLine(body: String, cause: String) async throws {
        let setup = try await Self.setup(frontmatter: "", body: body)
        defer { setup.delete() }

        let answer = try await setup.harness.call(Self.operation)
        let page = try await setup.harness.runHarness.registry.agentsGraph().execute(
            query: "{ diagnostics { code severity id path message } }", variables: [:], operationName: nil,
            viewer: nil)

        #expect(answer.hasPrefix("- ERROR FAILED_RENDER: "), "\(answer)")
        #expect(answer.contains("the agent does not start"), "\(answer)")
        #expect(answer.contains(cause), "\(answer)")
        #expect(answer.hasSuffix("(agent `\(AgentFolderFixture.helperID)`, file `\(setup.file)`)"), "\(answer)")
        #expect(page.contains("FAILED_RENDER"), "\(page)")
        #expect(
            setup.harness.runHarness.registry.catalog().definition(named: AgentFolderFixture.helperID) != nil,
            "the agent stays in the catalog, thus a person can correct it")
    }

    @Test(
        "an agent that is off, a correct template and a template that fails only at the render give no FAILED_RENDER",
        arguments: [
            ("enabled: false\n", "{% if tools %}Use the tools."),
            ("", "{% if tools %}Use the tools.{% endif %} $ARGUMENTS {{ tools }}"),
            ("", "{% include \"no-such-partial\" %}")
        ])
    func otherBodiesGiveNoFinding(frontmatter: String, body: String) async throws {
        let setup = try await Self.setup(frontmatter: frontmatter, body: body)
        defer { setup.delete() }

        #expect(try await !setup.harness.call(Self.operation).contains("FAILED_RENDER"))
    }

    @Test("edit agent refuses a body whose template does not parse, and corrects a body that is broken")
    func editAgentChecksTheBody() async throws {
        let setup = try await Self.setup(frontmatter: "", body: "Do the task.")
        defer { setup.delete() }
        let broken = Self.text(frontmatter: "", body: "{% if tools %}")

        let refusal = try await setup.harness.call(
            "edit agent", ["id": AgentFolderFixture.helperID, "body": "{% if tools %}"])
        #expect(refusal.contains("the agent does not start"), "\(refusal)")
        #expect(try await !setup.harness.call(Self.operation).contains("FAILED_RENDER"), "the file did not change")

        try setup.layer.write(broken, at: setup.path)
        try await setup.harness.runHarness.registry.reload()
        #expect(try await setup.harness.call(Self.operation).contains("FAILED_RENDER"))
        _ = try await setup.harness.call("edit agent", ["id": AgentFolderFixture.helperID, "body": "Do the task."])
        #expect(try await !setup.harness.call(Self.operation).contains("FAILED_RENDER"))
    }

    /// The tool over a layer with one agent.
    private struct Setup {
        /// The tool harness.
        let harness: AgentsToolHarness

        /// The layer of the agent.
        let layer: TemporaryLayer

        /// The path of the agent file in the layer.
        let path: String

        /// The absolute path of the agent file.
        var file: String { layer.root.appendingPathComponent(path).path }

        /// Deletes the files.
        func delete() {
            try? harness.delete()
            try? layer.delete()
        }
    }

    /// Gives the text of the agent file.
    ///
    /// - Parameters:
    ///   - frontmatter: More lines of the frontmatter.
    ///   - body: The body.
    /// - Returns: The text.
    private static func text(frontmatter: String, body: String) -> String {
        "---\nname: \(AgentFolderFixture.helperID)\ndescription: Helps.\n\(frontmatter)---\n\(body)\n"
    }

    /// Makes the tool over a layer with one agent.
    ///
    /// - Parameters:
    ///   - frontmatter: More lines of the frontmatter.
    ///   - body: The body of the agent.
    /// - Returns: The setup.
    private static func setup(frontmatter: String, body: String) async throws -> Setup {
        let path = AgentFolderFixture.documentPath(of: AgentFolderFixture.helperID)
        let layer = try TemporaryLayer.make(holding: [path: text(frontmatter: frontmatter, body: body)])
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        return Setup(harness: harness, layer: layer, path: path)
    }

    @Test("the line of a folder whose name is not a valid id gives only the file")
    func aDiagnosticWithNoAgentGivesOnlyTheFile() async throws {
        let layer = try TemporaryLayer.make(holdingAgent: AgentsGraphDiagnosticTests.invalidID)
        defer { try? layer.delete() }
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }
        let file = layer.root.appendingPathComponent(AgentDocumentPath.of(AgentsGraphDiagnosticTests.invalidID)).path

        let answer = try await harness.call(Self.operation)
        let diagnostic = try #require(harness.runHarness.registry.catalog().diagnostics.first)

        #expect(answer == "- ERROR INVALID_ID: \(diagnostic.message) (file `\(file)`)")
    }

    @Test("the answer has one line for each diagnostic of the catalog, in the order of the catalog")
    func eachDiagnosticGivesOneLine() async throws {
        let lower = try AgentsGraphTests.makeLayer(ids: [AgentFolderFixture.helperID])
        defer { try? lower.delete() }
        let higher = try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: AgentFolderFixture.helperID):
                AgentsGraphDiagnosticTests.undescribedAgent
        ])
        defer { try? higher.delete() }
        let harness = try await AgentsToolHarness.make(
            registry: AgentRegistry(layers: [lower.userLayer, higher.layer]))
        defer { try? harness.delete() }

        let lines = try await harness.call(Self.operation).split(separator: "\n")
        let codes = harness.runHarness.registry.catalog().diagnostics.map(\.code.rawValue)

        #expect(lines.count == codes.count)
        #expect(zip(lines, codes).allSatisfy { line, code in line.contains(" \(code): ") })
        #expect(lines.contains { $0.hasPrefix("- WARNING MISSING_DESCRIPTION: ") })
        #expect(lines.contains { $0.hasPrefix("- ADVISORY HIDDEN_COPY: ") })
    }

    @Test("a catalog with no diagnostic gives the success The catalog has no diagnostics.")
    func aCatalogWithNoDiagnosticSaysSo() async throws {
        let (harness, layer) = try await AgentsToolHarness.makeEmpty()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        #expect(try await harness.call(Self.operation) == "The catalog has no diagnostics.")
    }
}
