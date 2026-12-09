import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the alias table of the `schedules` tool (``SchedulesAliases``): each
/// verb alias of the catalog table of Extras and each verb alias that only
/// this tool has runs its operation, and the names of the fields of a
/// schedule reach their parameters.
///
/// Each alias is a literal of this suite, not a read of the table. Thus a name
/// that the table loses fails a case here.
@Suite("Schedules tool aliases")
struct SchedulesToolAliasTests {
    /// The verb aliases of `trash schedule`.
    private static let trashAliases = ["remove", "delete", "rm", "del", "cancel"]

    /// The verb aliases of the reads, with the op that each one is.
    private static let readAliases = [
        "get schedule": "show schedule", "read schedule": "show schedule", "all schedules": "list schedules"
    ]

    /// The verb aliases of `add schedule`.
    private static let addAliases = ["create", "new"]

    /// The verb aliases of `edit schedule`.
    private static let editAliases = ["update", "change"]

    @Test("each verb alias of trash moves the schedule to the Trash", arguments: trashAliases)
    func trashAlias(verb: String) async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        _ = try await harness.perform("\(verb) schedule", ["id": ScheduleFixture.id])

        #expect(harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id) == nil)
        await harness.tearDown()
    }

    @Test("untrash schedule restores the schedule")
    func untrashRestores() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)
        _ = try await harness.perform("trash schedule", ["id": ScheduleFixture.id])

        _ = try await harness.perform("untrash schedule", ["id": ScheduleFixture.id])

        #expect(harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id) != nil)
        await harness.tearDown()
    }

    @Test("each verb alias of a read gives the answer of its operation", arguments: readAliases.sorted { $0.key < $1.key })
    func readAlias(alias: (key: String, value: String)) async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)
        let fields: [String: Any] = alias.value.hasPrefix("show") ? ["id": ScheduleFixture.id] : [:]

        let aliased = try await harness.perform(alias.key, fields)

        #expect(try await aliased == harness.perform(alias.value, fields))
        await harness.tearDown()
    }

    @Test("each verb alias of add makes a schedule, with the field names cron and task", arguments: addAliases)
    func addAlias(verb: String) async throws {
        let harness = try await SchedulesToolHarness.make()

        _ = try await harness.perform(
            "\(verb) schedule", ["id": ScheduleFixture.id, "cron": ScheduleFixture.cron, "task": "Write it."])

        #expect(harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id)?.prompt == "Write it.")
        await harness.tearDown()
    }

    @Test("each verb alias of edit changes a schedule, with the field name tz", arguments: editAliases)
    func editAlias(verb: String) async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        _ = try await harness.perform("\(verb) schedule", ["id": ScheduleFixture.id, "tz": "Europe/Paris"])

        #expect(
            harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id)?.timeZone.identifier
                == "Europe/Paris")
        await harness.tearDown()
    }

    @Test("the name of the scheduled task, taskID, names the schedule")
    func taskIDNamesTheSchedule() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("show schedule", ["taskID": ScheduleFixture.id])

        #expect(answer.contains("id: \(ScheduleFixture.id)"), "\(answer)")
        await harness.tearDown()
    }
}
