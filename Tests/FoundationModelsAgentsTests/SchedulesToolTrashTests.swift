import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the Trash of the `schedules` tool (Extras `docs/SHARED-SURFACES.md`,
/// "The Trash"): `trash schedule` (aliases `remove`, `delete`, `rm`, `del` and
/// `cancel`) moves the folder of a schedule to the Trash of its layer,
/// `list schedules` with `is:trashed` shows the Trash, `restore schedule`
/// puts it back with a new record, and only `empty trash` deletes it, and its
/// record.
@Suite("Schedules tool Trash")
struct SchedulesToolTrashTests {
    /// Makes a harness with one schedule of this Mac, and fires it now one
    /// time, thus its record has one run.
    ///
    /// - Returns: The harness.
    /// - Throws: The error of the harness.
    private static func fired() async throws -> SchedulesToolHarness {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)
        _ = await harness.runner.startNow(ScheduleFixture.id)
        return harness
    }

    @Test("cancel schedule moves the schedule to the Trash: list schedules does not show it")
    func cancelTrashes() async throws {
        let harness = try await Self.fired()

        _ = try await harness.perform("cancel schedule", ["id": ScheduleFixture.id])

        #expect(try await !harness.perform("list schedules").contains("- \(ScheduleFixture.id)"))
        await harness.tearDown()
    }

    @Test("list schedules with is:trashed shows the schedule in the Trash, with its trash id")
    func trashedListShowsTheCopy() async throws {
        let harness = try await Self.fired()
        _ = try await harness.perform("remove schedule", ["id": ScheduleFixture.id])

        let answer = try await harness.perform("list schedules", ["filter": "is:trashed"])

        #expect(answer.contains("- \(ScheduleFixture.id) (in the Trash of the user layer, trash id"), "\(answer)")
        await harness.tearDown()
    }

    @Test("the record of a schedule in the Trash stays")
    func trashKeepsTheRecord() async throws {
        let harness = try await Self.fired()

        let before = await harness.store.record(of: ScheduleFixture.id)

        let answer = try await harness.perform("trash schedule", ["id": ScheduleFixture.id])

        #expect(answer.contains("Moved"), "\(answer)")
        #expect(harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id) == nil, "\(answer)")
        let after = await harness.store.record(of: ScheduleFixture.id)
        #expect(before?.runCount == 1)
        #expect(after?.created == before?.created)
        #expect(after?.runCount == before?.runCount)
        #expect(after?.lastFiring == before?.lastFiring)
        await harness.tearDown()
    }

    @Test("restore schedule puts the schedule back with a new record")
    func restoreRenewsTheRecord() async throws {
        let harness = try await Self.fired()
        _ = try await harness.perform("trash schedule", ["id": ScheduleFixture.id])

        let answer = try await harness.perform("putBack schedule", ["id": ScheduleFixture.id])

        #expect(harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id) != nil, "\(answer)")
        #expect(await harness.store.record(of: ScheduleFixture.id)?.runCount == 0)
        await harness.tearDown()
    }

    @Test("empty trash deletes the schedule for good, and its record")
    func emptyDeletesTheRecord() async throws {
        let harness = try await Self.fired()
        _ = try await harness.perform("trash schedule", ["id": ScheduleFixture.id])

        let answer = try await harness.perform("empty trash")

        #expect(answer.contains("Deleted 1 item of the Trash for good"), "\(answer)")
        #expect(await harness.store.record(of: ScheduleFixture.id) == nil)
        await harness.tearDown()
    }
}
