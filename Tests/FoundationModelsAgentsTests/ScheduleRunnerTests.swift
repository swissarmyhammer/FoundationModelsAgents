import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing
import ULID

/// Pins `ScheduleRunner`: the one scheduler of a process fires the schedules
/// of this machine only, records each firing and each result in the store,
/// skips a firing while the previous run works, ends a schedule with its
/// count or its one time, follows each reload of the registry, and fires a
/// firing that was due while the process was down one time at the start.
///
/// The clock is a `ManualScheduleClock`. No test waits on a time: a test
/// moves the clock, and then calls `tick()` or waits for the timer to wait
/// again.
@Suite("Schedule runner")
struct ScheduleRunnerTests {
    /// The id of this machine.
    static let machine = "this-mac"

    /// The start time of the clock: 2027-01-15T08:00:00Z.
    static let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// One minute, in seconds.
    static let minute: TimeInterval = 60

    /// The `machine` line of a schedule of this machine.
    static let thisMachine = "machine: \(machine)"

    /// The `schedule` line of a schedule that fires each minute.
    static let everyMinute = "schedule: every 1 minute"

    /// The lines of a schedule of this machine that fires each minute.
    static let minutely = [everyMinute, thisMachine]

    /// The lines of a schedule of another machine that fires each minute.
    static let otherMinutely = [everyMinute, "machine: other-mac"]

    /// The result of a run that a test ends.
    static let result = "The report is done."

    /// The parts of one test.
    struct Setup {
        /// The user layer that holds the schedule.
        let layer: TemporaryLayer

        /// The registry over the layer.
        let registry: AgentRegistry

        /// The store of the records.
        let store: InMemoryScheduleStateStore

        /// The seam that records each firing.
        let starter: RecordingFiringStarter

        /// The clock.
        let clock: ManualScheduleClock

        /// The scheduler.
        let runner: ScheduleRunner

        /// Writes the schedule file with the frontmatter `lines`, and
        /// reloads the registry.
        ///
        /// - Parameter lines: The lines of the frontmatter.
        /// - Throws: The error of the file system.
        func write(_ lines: [String]) async throws {
            try layer.write(ScheduleFixture.text(lines), at: ScheduleFixture.documentPath())
            try await registry.reload()
        }

        /// Makes a new scheduler over the same registry, store and clock: the
        /// scheduler of the next process. It is not started.
        ///
        /// - Returns: The scheduler.
        func restarted() -> ScheduleRunner {
            ScheduleRunner(
                registry: registry, machine: ScheduleRunnerTests.machine, store: store, starter: starter, clock: clock)
        }

        /// Stops the scheduler, ends each run, and removes the layer.
        func tearDown() async {
            await runner.stop()
            starter.finishAll()
            try? layer.delete()
        }
    }

    /// Makes a scheduler over one user layer, and loads the registry.
    ///
    /// - Parameters:
    ///   - lines: The lines of the frontmatter of the one schedule, or `nil`
    ///     for a layer with no schedule.
    ///   - records: The records of the last process.
    ///   - starter: The seam of the firings.
    /// - Returns: The setup. The scheduler is not started.
    /// - Throws: The error of the file system.
    static func makeSetup(
        _ lines: [String]? = minutely, records: [ScheduleRecord] = [],
        starter: RecordingFiringStarter = RecordingFiringStarter()
    ) async throws -> Setup {
        let files = lines.map { [ScheduleFixture.documentPath(): ScheduleFixture.text($0)] } ?? [:]
        let layer = try TemporaryLayer.make(holding: files)
        let registry = AgentRegistry(layers: [layer.layer(source: .user)])
        try await registry.load()
        let store = InMemoryScheduleStateStore(records: records)
        let clock = ManualScheduleClock(start: start)
        let runner = ScheduleRunner(
            registry: registry, machine: machine, store: store, starter: starter, clock: clock)
        return Setup(layer: layer, registry: registry, store: store, starter: starter, clock: clock, runner: runner)
    }

    /// Makes a started scheduler, moves the clock `minutes` forward, and
    /// fires each schedule that is due.
    ///
    /// - Parameters:
    ///   - lines: The lines of the frontmatter of the one schedule.
    ///   - minutes: The minutes to move the clock.
    ///   - starter: The seam of the firings.
    /// - Returns: The setup.
    /// - Throws: The error of the file system or the store.
    static func fired(
        _ lines: [String] = minutely, after minutes: Double = 1,
        starter: RecordingFiringStarter = RecordingFiringStarter()
    ) async throws -> Setup {
        let setup = try await makeSetup(lines, starter: starter)
        try await setup.runner.start()
        setup.clock.advance(by: minutes * minute)
        await setup.runner.tick()
        return setup
    }

    /// Makes the record of the schedule in the store of the last process.
    ///
    /// - Parameters:
    ///   - created: The first sight of the schedule, in minutes after
    ///     ``start``.
    ///   - lastFiring: The last firing, in minutes after ``start``.
    ///   - liveRunID: The live run of the last process, or `nil`.
    /// - Returns: The record.
    static func savedRecord(created: Double, lastFiring: Double, liveRunID: ULID? = nil) -> ScheduleRecord {
        var record = ScheduleRecord(id: ScheduleFixture.id, created: start.addingTimeInterval(created * minute))
        record.lastFiring = start.addingTimeInterval(lastFiring * minute)
        record.runCount = 1
        record.liveRunID = liveRunID
        return record
    }

    /// Gives the last result of a firing whose run worked when its process
    /// stopped.
    ///
    /// - Parameter number: The number of the firing.
    /// - Returns: The text.
    static func unrecorded(firing number: Int) -> String {
        "No result: the process stopped while the run of firing \(number) worked, thus its result was not recorded."
    }

    /// Ends the run of the first firing, and waits for its change.
    ///
    /// - Parameter setup: The setup, after one firing.
    /// - Throws: When no firing started.
    static func endFirstRun(of setup: Setup) async throws {
        _ = try #require(setup.starter.firings.first)
        var changes = setup.runner.changes.makeAsyncIterator()
        setup.starter.finish(0, with: result)
        _ = await changes.next()
    }

    // MARK: - Firing

    @Test("a due schedule of this machine fires one time, as firing 1")
    func dueScheduleFires() async throws {
        let setup = try await Self.fired()

        #expect(setup.starter.firings == [RecordingFiringStarter.Firing(id: ScheduleFixture.id, number: 1)])
        await setup.tearDown()
    }

    @Test("a schedule of another machine does not fire")
    func otherMachineDoesNotFire() async throws {
        let setup = try await Self.fired([Self.everyMinute, "machine: other-mac"])

        #expect(setup.starter.firings.isEmpty)
        await setup.tearDown()
    }

    @Test("a schedule with no machine does not fire")
    func noMachineDoesNotFire() async throws {
        let setup = try await Self.fired([Self.everyMinute])

        #expect(setup.starter.firings.isEmpty)
        await setup.tearDown()
    }

    @Test("a schedule with no machine gives why no Mac fires it, and how to fire it on this Mac")
    func noMachineGivesTheReason() async throws {
        let setup = try await Self.fired([Self.everyMinute])

        #expect(
            await setup.runner.state(of: ScheduleFixture.id)?.machineReason
                == "No machine is set, thus no Mac fires it. To fire it on this Mac, call edit schedule with this "
                + "id and machine: \"this\".")
        await setup.tearDown()
    }

    @Test("a schedule of another machine has the state otherMachine")
    func otherMachineHasItsState() async throws {
        let setup = try await Self.fired(Self.otherMinutely)

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.state == .otherMachine)
        await setup.tearDown()
    }

    @Test("a schedule of another machine gives that another Mac fires it, and how to fire it on this Mac")
    func otherMachineGivesTheReason() async throws {
        let setup = try await Self.fired(Self.otherMinutely)

        #expect(
            await setup.runner.state(of: ScheduleFixture.id)?.machineReason
                == "on another Mac, thus this Mac does not fire it. To fire it on this Mac, call edit schedule with "
                + "this id and machine: \"this\".")
        await setup.tearDown()
    }

    @Test("a schedule of another machine has no next firing on this machine")
    func otherMachineHasNoNextFiring() async throws {
        let setup = try await Self.fired(Self.otherMinutely)

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.nextFiring == nil)
        await setup.tearDown()
    }

    @Test("the runner makes no record of a schedule of another machine")
    func otherMachineHasNoRecord() async throws {
        let setup = try await Self.fired(Self.otherMinutely)

        #expect(await setup.store.record(of: ScheduleFixture.id) == nil)
        await setup.tearDown()
    }

    @Test("a schedule that its file turns off does not fire")
    func offDoesNotFire() async throws {
        let setup = try await Self.fired(Self.minutely + ["enabled: false"])

        #expect(setup.starter.firings.isEmpty)
        await setup.tearDown()
    }

    @Test("the end of a run gives the last result of the schedule")
    func runEndGivesTheResult() async throws {
        let setup = try await Self.fired()

        try await Self.endFirstRun(of: setup)

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.lastResult == Self.result)
        await setup.tearDown()
    }

    @Test("the end of a run is saved in the store")
    func runEndIsSaved() async throws {
        let setup = try await Self.fired()

        try await Self.endFirstRun(of: setup)

        #expect(await setup.store.record(of: ScheduleFixture.id)?.lastResult == Self.result)
        await setup.tearDown()
    }

    @Test("a firing while the run of the previous firing works is skipped, and counted")
    func overlapIsCounted() async throws {
        let setup = try await Self.fired()

        setup.clock.advance(by: Self.minute)
        await setup.runner.tick()

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.skippedCount == 1)
        await setup.tearDown()
    }

    @Test("a skipped firing starts no run")
    func overlapStartsNoRun() async throws {
        let setup = try await Self.fired()

        setup.clock.advance(by: Self.minute)
        await setup.runner.tick()

        #expect(setup.starter.firings.count == 1)
        await setup.tearDown()
    }

    @Test("a firing that cannot start a run gives the reason as the last result")
    func failedStartGivesTheReason() async throws {
        let reason = "No agent has the name reporter."

        let setup = try await Self.fired(starter: RecordingFiringStarter(failure: reason))

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.lastResult == reason)
        await setup.tearDown()
    }

    @Test("a store that cannot save does not stop a firing")
    func failingStoreStillFires() async throws {
        let setup = try await Self.makeSetup()
        let starter = RecordingFiringStarter()
        let runner = ScheduleRunner(
            registry: setup.registry, machine: Self.machine, store: FailingScheduleStateStore(), starter: starter,
            clock: setup.clock)
        try await runner.start()

        setup.clock.advance(by: Self.minute)
        await runner.tick()

        #expect(starter.firings.count == 1)
        await runner.stop()
        starter.finishAll()
        await setup.tearDown()
    }

    @Test("the states hold the schedules of this machine and of another machine")
    func statesHoldEachMachine() async throws {
        let setup = try await Self.makeSetup()
        try setup.layer.write(
            ScheduleFixture.text(Self.otherMinutely), at: ScheduleFixture.documentPath(of: "other-report"))
        try await setup.registry.reload()

        try await setup.runner.start()

        #expect(await setup.runner.states().map(\.id) == [ScheduleFixture.id, "other-report"])
        await setup.tearDown()
    }

    // MARK: - The end of a schedule

    @Test("a schedule with a count ends after its count of firings")
    func countEnds() async throws {
        let setup = try await Self.fired(Self.minutely + ["count: 1"])

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.state == .ended)
        await setup.tearDown()
    }

    @Test("a schedule that ran its count does not fire again")
    func countedDoesNotFireAgain() async throws {
        let setup = try await Self.fired(Self.minutely + ["count: 1"])
        try await Self.endFirstRun(of: setup)

        setup.clock.advance(by: Self.minute)
        await setup.runner.tick()

        #expect(setup.starter.firings.count == 1)
        await setup.tearDown()
    }

    @Test("a one-time schedule ends after its firing")
    func oneTimeEnds() async throws {
        let time = ISO8601DateFormatter().string(from: Self.start.addingTimeInterval(Self.minute))

        let setup = try await Self.fired(["schedule: \(time)", Self.thisMachine])

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.state == .ended)
        await setup.tearDown()
    }

    // MARK: - Restart

    @Test("a firing that was due while the process was down fires one time at the start")
    func missedFiringFiresOnce() async throws {
        let setup = try await Self.makeSetup(records: [Self.savedRecord(created: -10, lastFiring: -5)])

        try await setup.runner.start()

        #expect(setup.starter.firings == [RecordingFiringStarter.Firing(id: ScheduleFixture.id, number: 2)])
        await setup.tearDown()
    }

    @Test("the missed count counts the other firings of the gap")
    func missedCountCountsTheGap() async throws {
        let setup = try await Self.makeSetup(records: [Self.savedRecord(created: -10, lastFiring: -5)])

        try await setup.runner.start()

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.missedCount == 4)
        await setup.tearDown()
    }

    @Test("the live run of the last process does not skip the firing at the start")
    func liveRunEndsWithTheProcess() async throws {
        let record = Self.savedRecord(created: -10, lastFiring: -5, liveRunID: ULID())
        let setup = try await Self.makeSetup(records: [record])

        try await setup.runner.start()

        #expect(setup.starter.firings.count == 1)
        await setup.tearDown()
    }

    @Test("a stop while a run works saves that the result of the run was not recorded")
    func stopSavesTheMissingResult() async throws {
        let setup = try await Self.fired()

        await setup.runner.stop()

        #expect(await setup.store.record(of: ScheduleFixture.id)?.lastResult == Self.unrecorded(firing: 1))
        await setup.tearDown()
    }

    @Test("the start after a stop while a run worked clears the live run")
    func startAfterStopClearsTheLiveRun() async throws {
        let setup = try await Self.fired()
        await setup.runner.stop()

        let next = setup.restarted()

        try await next.start()

        #expect(await setup.store.record(of: ScheduleFixture.id)?.liveRunID == nil)
        await next.stop()
        await setup.tearDown()
    }

    @Test("the start after a stop while a run worked keeps the reason of the missing result")
    func startAfterStopKeepsTheReason() async throws {
        let setup = try await Self.fired()
        await setup.runner.stop()

        let next = setup.restarted()

        try await next.start()

        #expect(await setup.store.record(of: ScheduleFixture.id)?.lastResult == Self.unrecorded(firing: 1))
        await next.stop()
        await setup.tearDown()
    }

    @Test("a live run of a process that ended with no stop gets the reason of the missing result at the start")
    func startGivesTheMissingResult() async throws {
        let record = Self.savedRecord(created: -10, lastFiring: -5, liveRunID: ULID())
        let setup = try await Self.makeSetup(records: [record])

        try await setup.runner.start()

        #expect(await setup.store.record(of: ScheduleFixture.id)?.lastResult == Self.unrecorded(firing: 1))
        await setup.tearDown()
    }

    @Test("the first sight of a schedule is saved in the store at the start")
    func firstSightIsSaved() async throws {
        let setup = try await Self.makeSetup()

        try await setup.runner.start()

        #expect(await setup.store.record(of: ScheduleFixture.id)?.created == Self.start)
        await setup.tearDown()
    }

    // MARK: - Reload

    @Test("a schedule that a reload adds fires at its time")
    func reloadAddsASchedule() async throws {
        let setup = try await Self.makeSetup(nil)
        try await setup.runner.start()
        try await setup.write(Self.minutely)
        await setup.runner.tick()

        setup.clock.advance(by: Self.minute)
        await setup.runner.tick()

        #expect(setup.starter.firings.count == 1)
        await setup.tearDown()
    }

    @Test("a schedule that a reload removes has no state")
    func reloadRemovesASchedule() async throws {
        let setup = try await Self.makeSetup()
        try await setup.runner.start()

        try setup.layer.remove(ScheduleFixture.documentPath())
        try await setup.registry.reload()
        await setup.runner.tick()

        #expect(await setup.runner.state(of: ScheduleFixture.id) == nil)
        await setup.tearDown()
    }

    @Test("a schedule that a reload turns off is paused")
    func reloadTurnsAScheduleOff() async throws {
        let setup = try await Self.makeSetup()
        try await setup.runner.start()

        try await setup.write(Self.minutely + ["enabled: false"])
        await setup.runner.tick()

        #expect(await setup.runner.state(of: ScheduleFixture.id)?.state == .paused)
        await setup.tearDown()
    }

    @Test("a reload gives the change of the added schedule, with no call of tick")
    func reloadGivesAChange() async throws {
        let setup = try await Self.makeSetup(nil)
        try await setup.runner.start()
        let changes = setup.runner.changes

        try await setup.write(Self.minutely)
        await setup.runner.stop()

        var received: [ChangedIDs] = []
        for await change in changes {
            received.append(change)
        }
        #expect(received == [ChangedIDs(added: [ScheduleFixture.id])])
        await setup.tearDown()
    }

    @Test("a reload that moves a schedule to another machine gives the change of the schedule")
    func reloadToAnotherMachineGivesAChange() async throws {
        let setup = try await Self.makeSetup()
        try await setup.runner.start()
        let changes = setup.runner.changes

        try await setup.write(Self.otherMinutely)
        await setup.runner.stop()

        var received: [ChangedIDs] = []
        for await change in changes {
            received.append(change)
        }
        #expect(received == [ChangedIDs(changed: [ScheduleFixture.id])])
        await setup.tearDown()
    }

    @Test("a schedule that fires here again does not run the firings of its pause")
    func resumeSkipsThePause() async throws {
        let setup = try await Self.makeSetup()
        try await setup.runner.start()
        try await setup.write(Self.minutely + ["enabled: false"])
        await setup.runner.tick()
        setup.clock.advance(by: 5 * Self.minute)

        try await setup.write(Self.minutely)
        await setup.runner.tick()

        #expect(
            await setup.runner.state(of: ScheduleFixture.id)?.nextFiring == Self.start.addingTimeInterval(6 * Self.minute))
        await setup.tearDown()
    }

    // MARK: - Timer

    @Test("the timer fires a due schedule with no call of tick")
    func timerFires() async throws {
        let setup = try await Self.makeSetup()
        try await setup.runner.start()
        await setup.clock.waitForSleepers(atLeast: 1)

        setup.clock.advance(by: Self.minute)
        await setup.clock.waitForSleepers(atLeast: 1)

        #expect(setup.starter.firings.count == 1)
        await setup.tearDown()
    }
}
