import FoundationModels
import FoundationModelsExtras
import Testing

@testable import FoundationModelsAgents

/// Pins that the schedules are no model tool (step 5 of the tool plan): the
/// model view of the operations is empty, `SchedulesTool` is not a `Tool`, and
/// `perform(_:)` still runs each operation, as the resolver of a field of the
/// group `schedules` does.
@Suite("Schedules are no model tool")
struct SchedulesToolOperationLookupTests {
    @Test("the operations of the schedules have no model view, and the value is not a Tool")
    func schedulesAreNoModelTool() async throws {
        let harness = try await SchedulesToolHarness.make()
        let hasModelOperations = harness.tool.operationTool.hasModelOperations
        let isTool = (harness.tool as Any) is any Tool
        await harness.tearDown()

        #expect(!hasModelOperations)
        #expect(!isTool)
    }

    @Test("perform gives the answer of the operation through OperationTool.perform")
    func performGivesTheAnswerOfTheOperation() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.tool.perform(GeneratedContent(properties: ["op": "list schedules"]))

        #expect(try await answer == harness.perform("list schedules"))
        await harness.tearDown()
    }
}
