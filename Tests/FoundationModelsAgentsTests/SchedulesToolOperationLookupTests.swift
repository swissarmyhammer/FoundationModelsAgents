import FoundationModels
import FoundationModelsExtras
import Testing

@testable import FoundationModelsAgents

/// Pins the operation that the shared `OperationLookup` of Extras gives for a
/// call of the `schedules` tool.
///
/// The lookup classifies a model call, and the tool resolves the op through
/// its model view, as Extras' `OperationTool.operationDescriptor(for:)`
/// does. Each operation of the tool is in GraphQL only, thus a model call
/// of each form of an op gives no operation. `perform(_:)` still runs each
/// operation, as the resolver of a field of the group `schedules` does.
@Suite("Schedules tool operation lookup")
struct SchedulesToolOperationLookupTests {
    /// Each form of an op that a model can send: the short model form, a
    /// verb synonym, a word of a verb family, and the declared name.
    private static let forms = [
        "start", "run schedule", "run", "get schedule", "read schedule", "delete schedule", "pause schedule",
        "list schedules"
    ]

    @Test("each form of an op gives no operation: each operation is in GraphQL only", arguments: forms)
    func formGivesNoOperation(op: String) async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = OperationLookup(tools: [harness.tool]).operation(tool: harness.tool.name, op: op)

        #expect(answer == .unresolved)
        await harness.tearDown()
    }

    @Test("an unknown op gives no operation")
    func unknownOpGivesNoOperation() async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = OperationLookup(tools: [harness.tool]).operation(tool: harness.tool.name, op: "fly schedule")

        #expect(answer == .unresolved)
        await harness.tearDown()
    }

    @Test("perform gives the answer of the operation through OperationTool.perform")
    func performGivesTheAnswerOfTheOperation() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.tool.perform(GeneratedContent(properties: ["op": "list schedules"]))

        #expect(try await answer == harness.perform("list schedules"))
        await harness.tearDown()
    }

    @Test("the lookup finds the tool as an operation tool")
    func lookupFindsTheTool() async throws {
        let harness = try await SchedulesToolHarness.make()

        #expect(OperationLookup.describing(harness.tool)?.name == harness.tool.name)
        await harness.tearDown()
    }
}
