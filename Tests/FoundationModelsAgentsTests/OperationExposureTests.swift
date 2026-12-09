import Foundation
import FoundationModelsExtras
import Operations
import Testing

@testable import FoundationModelsAgents

/// Pins the exposure of each operation of the `agents` tool and of the
/// `schedules` tool: the model view (the operations that a model sees in the
/// tool) and the field view (the operations of the GraphQL group).
///
/// The table is the contract of 2026-12-08, "How a tool is offered to a
/// model": the work verbs of an agent are in the two surfaces, `send caller`
/// is in the tool only, and each other operation is in GraphQL only.
@Suite("Operation exposure")
struct OperationExposureTests {
    /// The op strings of the model view of the `agents` tool, in tool order.
    private static let agentsModelView = [
        "search agents", "start agent", "check agent", "cancel agent", "send agent", "send caller"
    ]

    /// The op strings of the field view of the `agents` tool, in tool order:
    /// each operation but `send caller`.
    private static let agentsFieldView = [
        "list agents", "show agent", "search agents", "start agent", "check agent", "cancel agent", "add agent",
        "edit agent", "trash agent", "restore agent", "empty trash", "enable agent", "disable agent", "tag agent",
        "untag agent", "list diagnostics", "send agent"
    ]

    @Test("the model view of the agents tool is the work verbs and send caller")
    func theAgentsModelViewIsTheWorkVerbs() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(harness.tool.operationTool.modelOperations.map(\.opString) == Self.agentsModelView)
    }

    @Test("the field view of the agents tool is each operation but send caller")
    func theAgentsFieldViewHasNoSendCaller() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(harness.tool.operationTool.fieldOperationDescriptors.map(\.opString) == Self.agentsFieldView)
    }

    @Test("each operation of the agents tool states its exposure")
    func eachAgentsOperationStatesItsExposure() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(harness.tool.operationTool.operationDescriptors.filter { !$0.statesExposure }.map(\.opString) == [])
    }

    @Test("the schedules tool has no model operation")
    func theSchedulesToolHasNoModelOperation() async throws {
        let harness = try await SchedulesToolHarness.make()
        let hasModelOperations = harness.tool.operationTool.hasModelOperations
        await harness.tearDown()

        #expect(!hasModelOperations)
    }

    @Test("the field view of the schedules tool is each operation")
    func theSchedulesFieldViewIsEachOperation() async throws {
        let harness = try await SchedulesToolHarness.make()
        let fieldView = harness.tool.operationTool.fieldOperationDescriptors.map(\.opString)
        await harness.tearDown()

        #expect(fieldView == SchedulesTool.operations.map(\.opString))
    }

    @Test("each operation of the schedules tool states its exposure")
    func eachSchedulesOperationStatesItsExposure() async throws {
        let harness = try await SchedulesToolHarness.make()
        let descriptors = harness.tool.operationTool.operationDescriptors
        await harness.tearDown()

        #expect(descriptors.filter { !$0.statesExposure }.map(\.opString) == [])
    }

    @Test("the schema of the schedules tool has no property")
    func theSchedulesSchemaHasNoProperty() async throws {
        let harness = try await SchedulesToolHarness.make()
        let schema = try JSONEncoder().encode(harness.tool.parameters)
        await harness.tearDown()

        let root = try #require(try JSONSerialization.jsonObject(with: schema) as? [String: Any])
        #expect((root["properties"] as? [String: Any])?.keys.sorted() ?? [] == [])
    }
}
