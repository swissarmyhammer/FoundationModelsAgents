import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins the state record of a schedule around the Trash (decided,
/// 2026-12-07): the record stays while the file is in the Trash, the empty of
/// the Trash deletes it, and a restore starts a new record.
@Suite("Schedule record and the Trash")
struct ScheduleRecordTrashTests {
    @Test("forgetRecords deletes the stored record of a schedule that is not live")
    func forgetDeletesTheRecord() async throws {
        let setup = try await ScheduleRunnerTests.fired()
        try setup.layer.remove(ScheduleFixture.documentPath())
        try await setup.registry.reload()

        await setup.runner.forgetRecords(of: [ScheduleFixture.id])

        #expect(await setup.store.record(of: ScheduleFixture.id) == nil)
        await setup.tearDown()
    }

    @Test("forgetRecords keeps the record of a schedule that a live file has")
    func forgetKeepsALiveRecord() async throws {
        let setup = try await ScheduleRunnerTests.fired()

        await setup.runner.forgetRecords(of: [ScheduleFixture.id])

        #expect(await setup.store.record(of: ScheduleFixture.id) != nil)
        await setup.tearDown()
    }

    @Test("renewRecord starts a new record at the current time")
    func renewStartsANewRecord() async throws {
        let setup = try await ScheduleRunnerTests.fired()

        await setup.runner.renewRecord(of: ScheduleFixture.id)

        #expect(await setup.store.record(of: ScheduleFixture.id) == ScheduleRecord(id: ScheduleFixture.id, created: setup.clock.now))
        await setup.tearDown()
    }
}
