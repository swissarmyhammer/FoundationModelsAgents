import Foundation
import Operations
import Testing

@testable import FoundationModelsAgents

/// Pins that the text that a model reads in the `agents` tool names no
/// operation that the model does not have: the description and the schema
/// name only the operations of the model view, and a correction that sends
/// the model to a GraphQL-only operation names the field of the group.
@Suite("Model text of the exposure")
struct ModelTextExposureTests {
    /// The op strings of the operations of the `agents` tool that are in
    /// GraphQL only.
    ///
    /// - Parameter harness: The harness of the tool.
    /// - Returns: The op strings.
    private static func graphQLOnlyOps(of harness: AgentsToolHarness) -> [String] {
        harness.tool.operationTool.operations.filter { !$0.exposure.includesTool }.map(\.opString)
    }

    @Test("the description of the agents tool names no GraphQL-only operation")
    func theDescriptionNamesNoGraphQLOnlyOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let named = Self.graphQLOnlyOps(of: harness).filter { harness.tool.description.contains($0) }

        #expect(named == [])
    }

    @Test("the description of the agents tool has the guidance of the group agents")
    func theDescriptionHasTheGroupGuidance() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let guidance = try harness.runHarness.registry.agentsGraph().catalogGroup.toolGuidance()

        #expect(harness.tool.description.contains(guidance.joined(separator: "\n")))
    }

    @Test("the schema of the agents tool names no GraphQL-only operation")
    func theSchemaNamesNoGraphQLOnlyOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let schema = String(decoding: try JSONEncoder().encode(harness.tool.parameters), as: UTF8.self)

        let named = Self.graphQLOnlyOps(of: harness).filter { schema.contains($0) }

        #expect(named == [])
    }

    @Test("the correction of an agent that is off names the update with enabled of the group agents")
    func theDisabledCorrectionNamesTheUpdate() {
        let correction = AgentsToolText.disabledAgent("reviewer", available: []).correction

        #expect(
            correction.contains(
                GroupCorrection.use(#"update(input: {id: "reviewer", enabled: true})"#, in: AgentsGraph.endpointName)))
    }
}
