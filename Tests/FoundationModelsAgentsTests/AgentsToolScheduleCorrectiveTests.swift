@testable import FoundationModelsAgents
import Operations
import Testing

/// Pins the one corrective of the `agents` tool for an op on a schedule: each
/// schedule operation is in GraphQL only, in the group `schedules`, and the
/// `agents` tool has no schedule operation.
@Suite("Agents tool schedule corrective")
struct AgentsToolScheduleCorrectiveTests {
    /// The text for a person of each op on a schedule: it names no operation.
    static let message = "Schedules aren’t managed with agents."

    @Test(
        "an op on a schedule gives the GraphQL-only text of the matching schedule operation",
        arguments: [
            ("schedule agent", "add schedule"), ("schedule", "add schedule"), ("agent_schedule", "add schedule"),
            ("list schedules", "list schedules"), ("show schedule", "show schedule"),
            ("edit schedule", "edit schedule"), ("cancel schedule", "trash schedule"),
            ("pause schedule", "disable schedule"), ("resume schedule", "enable schedule"),
            ("start schedule", "start schedule"), ("run schedule", "start schedule"),
            ("add schedule", "add schedule"), ("remove schedule", "trash schedule"),
            ("delete schedule", "trash schedule"), ("find schedules", "search schedules"),
            ("Schedule_List", "list schedules"), ("tag schedule", "tag schedule")
        ])
    func anOpOnAScheduleNamesTheOperation(op: String, scheduleOp: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call(op, ["id": "morning", "prompt": "Review.", "schedule": "0 9 * * *"])

        #expect(
            answer
                == AgentsToolRefusal.unknownOperation(
                    TwoPartText(
                        message: Self.message,
                        correction: OperationError.graphQLOnlyOperation(
                            opString: scheduleOp, group: SchedulesGraph.endpointName
                        ).description)
                ).toolAnswer)
    }

    @Test("an op on a schedule that no schedule operation does names no operation and no tool")
    func anUnknownOpOnAScheduleNamesNoOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call("check schedule", ["id": "morning"])

        #expect(
            answer
                == AgentsToolRefusal.unknownOperation(
                    TwoPartText(message: Self.message, correction: "The agents tool has no schedule operations.")
                ).toolAnswer)
    }
}
