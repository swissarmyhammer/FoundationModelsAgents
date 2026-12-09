@testable import FoundationModelsAgents
import Testing

/// Pins the one corrective of the `agents` tool for an op on a schedule: the
/// schedules are in the `schedules` tool (``SchedulesTool``), and the
/// `agents` tool has no schedule operation.
@Suite("Agents tool schedule corrective")
struct AgentsToolScheduleCorrectiveTests {
    @Test(
        "an op on a schedule names the matching operation of the schedules tool",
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

        #expect(answer == AgentsToolRefusal.unknownOperation(AgentsToolText.useTheSchedulesTool(op: scheduleOp)).toolAnswer)
    }

    @Test("an op on a schedule that the schedules tool does not have names the tool only")
    func anUnknownOpOnAScheduleNamesTheTool() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call("check schedule", ["id": "morning"])

        #expect(answer == AgentsToolRefusal.unknownOperation(AgentsToolText.useTheSchedulesTool(op: nil)).toolAnswer)
    }
}
