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
