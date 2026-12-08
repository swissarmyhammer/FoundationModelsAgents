import FoundationModels
import FoundationModelsExtras
import Testing

@testable import FoundationModelsAgents

/// Pins the operation that the shared `OperationLookup` of Extras gives for a
/// call of the `schedules` tool.
///
/// The lookup asks the tool, and the tool resolves the op as its own call
/// does: the short model form, each verb synonym and the verb families give
/// the declared name, for example `start schedule`. A call that the tool
/// refuses gives no operation.
@Suite("Schedules tool operation lookup")
struct SchedulesToolOperationLookupTests {
    /// Each form of an op that a model can send, with the declared name of
    /// its operation: the short model form, a verb synonym, a word of a verb
    /// family, and the declared name.
    private static let forms = [
        ("start", "start schedule"), ("run schedule", "start schedule"), ("run", "start schedule"),
        ("get schedule", "show schedule"), ("read schedule", "show schedule"), ("delete schedule", "trash schedule"),
        ("pause schedule", "disable schedule"), ("list schedules", "list schedules")
    ]

    @Test("each form of an op gives the declared name of its operation", arguments: forms)
    func formGivesTheDeclaredName(op: String, declared: String) async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = OperationLookup(tools: [harness.tool]).operation(tool: harness.tool.name, op: op)

        #expect(answer.descriptor?.opString == declared)
        await harness.tearDown()
    }

    @Test("an unknown op gives no operation")
    func unknownOpGivesNoOperation() async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = OperationLookup(tools: [harness.tool]).operation(tool: harness.tool.name, op: "fly schedule")

        #expect(answer == .unresolved)
        await harness.tearDown()
    }

    @Test("perform gives the answer that a call gives")
    func performGivesTheAnswerOfACall() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.tool.perform(GeneratedContent(properties: ["op": "list schedules"]))

        #expect(try await answer == harness.call("list schedules"))
        await harness.tearDown()
    }

    @Test("the lookup finds the tool as an operation tool")
    func lookupFindsTheTool() async throws {
        let harness = try await SchedulesToolHarness.make()

        #expect(OperationLookup.describing(harness.tool)?.name == harness.tool.name)
        await harness.tearDown()
    }
}
