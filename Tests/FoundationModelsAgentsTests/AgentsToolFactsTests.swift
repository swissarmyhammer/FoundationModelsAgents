import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Tests of the facts that the work operations of the `agents` tool declare.
///
/// A deny rule reads the facts of an operation, for a call of a model and for
/// the GraphQL field of a person alike. An operation that declares no facts
/// gets the default `change`, which a rule about `delegate` does not see.
@Suite("The facts of the agents tool")
struct AgentsToolFactsTests {
    @Test(
        "a work operation declares its facts",
        arguments: [
            ("start agent", [OperationFact.delegate]),
            ("send agent", [OperationFact.delegate]),
            ("send caller", [OperationFact.delegate]),
            ("cancel agent", [OperationFact.change]),
            ("check agent", [OperationFact.read])
        ])
    func workOperationDeclaresItsFacts(op: String, facts: [OperationFact]) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let descriptor = harness.tool.operationTool.operationDescriptors.first { $0.opString == op }

        #expect(descriptor?.declaredFacts == facts)
    }
}
