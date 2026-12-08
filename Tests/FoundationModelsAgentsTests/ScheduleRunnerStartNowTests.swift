import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins `ScheduleRunner.startNow(_:)`, the work of `start schedule`: a
/// schedule of this machine fires one time now through the seam of the host,
/// also when it is paused. The firing does not move the schedule. A schedule
/// of another machine, an ended schedule, and a schedule whose run works now
/// start nothing. Also pins `ScheduleRunner.end(of:)`, which the refusal of
/// `enable schedule` reads.
///
/// The clock is a `ManualScheduleClock`: no test waits on a time.
@Suite("Schedule runner start now")
struct ScheduleRunnerStartNowTests {
    /// Makes a started scheduler over one schedule, with no firing yet.
    ///
    /// - Parameter lines: The lines of the frontmatter of the schedule.
    /// - Returns: The setup.
    /// - Throws: The error of the file system or the store.
    private static func started(_ lines: [String] = ScheduleRunnerTests.minutely) async throws
        -> ScheduleRunnerTests.Setup
    {
        let setup = try await ScheduleRunnerTests.makeSetup(lines)
        try await setup.runner.start()
        return setup
    }

    @Test("start now fires a schedule of this machine one time, as firing 1")
    func startNowFires() async throws {
        let setup = try await Self.started()

        _ = await setup.runner.startNow(ScheduleFixture.id)

        #expect(setup.starter.firings == [RecordingFiringStarter.Firing(id: ScheduleFixture.id, number: 1)])
        await setup.tearDown()
    }

    @Test("start now gives the run and the number of the firing")
    func startNowGivesTheRun() async throws {
        let setup = try await Self.started()

        let start = await setup.runner.startNow(ScheduleFixture.id)
        let state = await setup.runner.state(of: ScheduleFixture.id)

        #expect(start == .started(runID: try #require(state?.liveRunID), firing: 1))
        await setup.tearDown()
    }

    @Test("start now does not move the schedule: its last firing, the base of the next firing, stays")
    func startNowKeepsTheFiringBase() async throws {
        let setup = try await Self.started()

        _ = await setup.runner.startNow(ScheduleFixture.id)

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.lastFiring == nil)
        await setup.tearDown()
    }

    @Test("a paused schedule of this machine starts now")
    func pausedScheduleStartsNow() async throws {
        let setup = try await Self.started(ScheduleRunnerTests.minutely + ["enabled: false"])

        _ = await setup.runner.startNow(ScheduleFixture.id)

        #expect(setup.starter.firings.count == 1)
        await setup.tearDown()
    }

    @Test("a schedule of another machine does not start now")
    func otherMachineDoesNotStart() async throws {
        let setup = try await Self.started([ScheduleRunnerTests.everyMinute, "machine: other-mac"])

        let start = await setup.runner.startNow(ScheduleFixture.id)

        #expect(start == .notOnThisMachine)
        #expect(setup.starter.firings.isEmpty)
        await setup.tearDown()
    }

    @Test("start now while the run of a firing works starts nothing")
    func liveRunStartsNothing() async throws {
        let setup = try await Self.started()
        _ = await setup.runner.startNow(ScheduleFixture.id)
        let runID = try #require(await setup.runner.state(of: ScheduleFixture.id)?.liveRunID)

        let second = await setup.runner.startNow(ScheduleFixture.id)

        #expect(second == .running(runID))
        await setup.tearDown()
    }

    @Test("an ended schedule does not start now, and its end comes back")
    func endedScheduleDoesNotStart() async throws {
        let setup = try await Self.started(ScheduleRunnerTests.minutely + ["count: 1"])
        _ = await setup.runner.startNow(ScheduleFixture.id)
        try await ScheduleRunnerTests.endFirstRun(of: setup)

        let start = await setup.runner.startNow(ScheduleFixture.id)

        #expect(start == .ended(.countReached(1)))
        await setup.tearDown()
    }

    @Test("the end of a schedule comes from the record of this machine: a reached count")
    func endReadsTheRecord() async throws {
        let setup = try await Self.started(ScheduleRunnerTests.minutely + ["count: 1"])
        _ = await setup.runner.startNow(ScheduleFixture.id)

        #expect(await setup.runner.end(of: ScheduleFixture.id) == .countReached(1))
        await setup.tearDown()
    }

    @Test("a schedule that fires again has no end")
    func activeScheduleHasNoEnd() async throws {
        let setup = try await Self.started()

        #expect(await setup.runner.end(of: ScheduleFixture.id) == nil)
        await setup.tearDown()
    }
}
