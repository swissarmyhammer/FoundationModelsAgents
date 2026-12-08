import FoundationModelsExtras
import Operations
import Testing

@testable import FoundationModelsAgents

/// Pins the facts that each operation of the `schedules` tool states
/// (`OperationFact`): `.read` for each read, `.change` for each write and for
/// `trash schedule` and `restore schedule`, `.delete` for `empty trash`, and
/// `.delegate` for `start schedule`, which starts a run of an agent.
@Suite("Schedules tool marks")
struct SchedulesToolMarkTests {
    /// The facts of each operation, by op, in tool order.
    private static let facts: [(op: String, facts: [OperationFact])] = [
        ("list schedules", [.read]), ("show schedule", [.read]), ("search schedules", [.read]),
        ("list diagnostics", [.read]), ("add schedule", [.change]), ("edit schedule", [.change]),
        ("trash schedule", [.change]), ("restore schedule", [.change]), ("empty trash", [.delete]),
        ("enable schedule", [.change]), ("disable schedule", [.change]), ("tag schedule", [.change]),
        ("untag schedule", [.change]), ("start schedule", [.delegate])
    ]

    @Test("each operation states its facts")
    func eachOperationStatesItsFacts() async throws {
        let harness = try await SchedulesToolHarness.make()
        let descriptors = harness.tool.operationTool.operationDescriptors

        #expect(descriptors.map(\.opString) == Self.facts.map(\.op))
        #expect(descriptors.map(\.facts) == Self.facts.map(\.facts))
        await harness.tearDown()
    }

    @Test("only the reads have the read-only mark, and no read has a write verb")
    func readOnlyMarks() async throws {
        let harness = try await SchedulesToolHarness.make()
        let descriptors = harness.tool.operationTool.operationDescriptors

        #expect(
            descriptors.filter(\.isReadOnly).map(\.opString)
                == ["list schedules", "show schedule", "search schedules", "list diagnostics"])
        #expect(OperationMarkCheck.readOnlyOperationsWithWriteVerb(in: descriptors).isEmpty)
        #expect(OperationMarkCheck.operationsWithNoFirstSentence(in: descriptors).isEmpty)
        await harness.tearDown()
    }
}
