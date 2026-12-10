import Foundation
import FoundationModelsExtras
import Logging
import ULID

/// The one scheduler of a process: it fires the schedules of this machine.
///
/// A host makes one runner for each process, over the ``AgentRegistry`` of
/// the user layer and the open project layers, and calls ``start()`` after
/// the first `load()` of the registry. The runner reads
/// ``AgentRegistry/scheduleCatalog()`` at each pass. Thus each reload of the
/// registry adds, changes and drops schedules: the runner follows each new
/// catalog of the registry, as ``AgentRegistry/onReload`` gives it, and makes
/// one pass for each.
///
/// The runner fires only a schedule whose `machine` key is the id of this
/// machine. A schedule with no `machine` key fires on no machine, thus two
/// Macs never fire the same schedule: its state is `unassigned`, and its
/// ``ScheduleState/machineReason`` tells how to fire it on this Mac. A
/// schedule whose `machine` key is another machine does not fire here, and
/// the runner keeps no record of it: its state is `otherMachine`, and its
/// ``ScheduleState/machineReason`` tells that another Mac fires it. A
/// schedule that is paused or ended does not fire (``ScheduleState``).
///
/// The runner keeps one ``ScheduleRecord`` for each schedule of this machine,
/// and saves each change of a record in the ``ScheduleStateStore`` of the
/// host. At ``start()``, it reads the records of the last process. A firing
/// that was due while the process was down fires one time at the start, and
/// the missed count of the record counts the other firings of the gap. The
/// run of a firing does not outlive its process, thus the start clears the
/// live run of each record.
///
/// A firing starts its run through the ``ScheduleFiringStarter`` of the host.
/// A firing that is due while the run of the previous firing works is
/// skipped, and counted. The result of each run goes into the record.
///
/// One timer waits for the earliest next firing, on the clock seam
/// (``AgentScheduleClock``), and at most ``maximumWait`` at a time.
///
/// The runner writes one log record for each start, failed start, skip, miss
/// and end, with the schedule id, the firing number and the reason. No record
/// holds the prompt of a schedule or the result of a run.
///
/// ``changes`` gives the ids of the schedules whose state changed, for each
/// pass and each end of a run. The `schedules` endpoint of a later card
/// appends each change to its change log.
public actor ScheduleRunner {
    /// The longest single wait of the timer: one minute. The clock of the
    /// system waits on the continuous clock, which does not see a change of
    /// the time of the system clock. Thus the timer reads the time again at
    /// least each minute, the shortest interval of a schedule
    /// (``AgentScheduleSpec/shortestInterval``).
    static let maximumWait = TimeInterval(AgentScheduleSpec.shortestInterval)

    /// Where the runner is in its life.
    private enum Phase {
        /// Made: ``start()`` was not called.
        case made

        /// Started: the runner fires schedules.
        case started

        /// Stopped: the runner fires nothing again.
        case stopped
    }

    /// The registry whose schedule catalog the runner reads.
    let registry: AgentRegistry

    /// The id of this machine: the `machine` key of each schedule that this
    /// runner fires. The value is an opaque id that the host gives: a hash of
    /// the hardware id of the Mac. It is never a computer name or a plain
    /// hardware id, because a schedule of a project layer can go into git.
    /// The computer name is a display name only.
    public nonisolated let machine: String

    /// The display name of this Mac, for example its computer name, as the
    /// host gives it. ``start()`` writes it into the machines file of this
    /// Mac, thus each Mac of the user can show it. It is a display name only.
    public nonisolated let machineName: String

    /// The store of the records of this machine.
    private let store: any ScheduleStateStore

    /// The seam of the host that starts the run of each firing.
    private let starter: any ScheduleFiringStarter

    /// The time source.
    let clock: any AgentScheduleClock

    /// The publisher of ``changes``.
    private let broadcaster = AsyncBroadcaster<ChangedIDs>()

    /// The logger of the firings, the ends and the failures of the store.
    private let logger = Logger(label: AgentsTelemetry.logLabel)

    /// Where the runner is in its life.
    private var phase = Phase.made

    /// The record of each schedule that this machine fired or saw, by id.
    /// Each change goes to the store at once.
    private var records: [String: ScheduleRecord] = [:]

    /// The state of each schedule that ``changes`` last gave, by id.
    private var published: [String: ScheduleState] = [:]

    /// The task that waits for the end of the live run of each schedule, by
    /// id.
    private var runWatchers: [String: Task<Void, Never>] = [:]

    /// The stream of the catalogs of the registry that the runner follows.
    /// ``stop()`` finishes it.
    private var reloads: AsyncStream<AgentCatalog>.Continuation?

    /// The task that makes one pass for each catalog of the registry.
    private var follow: Task<Void, Never>?

    /// The timer task.
    private var timer: Task<Void, Never>?

    /// The last step: a pass or the end of a run. Each step waits for the
    /// step before it, thus two steps never change one record at the same
    /// time.
    private var lastStep: Task<Void, Never>?

    /// Makes the runner. It reads nothing: call ``start()``.
    ///
    /// - Parameters:
    ///   - registry: The registry of the schedules.
    ///   - machine: The id of this machine: an opaque id that the host
    ///     gives, a hash of the hardware id of the Mac. It is never a
    ///     computer name or a plain hardware id, because a schedule of a
    ///     project layer can go into git. The computer name is a display
    ///     name only.
    ///   - machineName: The display name of this Mac, for example its
    ///     computer name. ``start()`` writes it into the machines file of
    ///     this Mac.
    ///   - store: The store of the records of this machine.
    ///   - starter: The seam of the host that starts each firing.
    ///   - clock: The time source. The default is the clock of the system.
    public init(
        registry: AgentRegistry, machine: String, machineName: String, store: any ScheduleStateStore,
        starter: any ScheduleFiringStarter, clock: any AgentScheduleClock = SystemScheduleClock()
    ) {
        self.registry = registry
        self.machine = machine
        self.machineName = machineName
        self.store = store
        self.starter = starter
        self.clock = clock
    }

    /// Each change of the states of the schedules of this machine, after
    /// the access.
    ///
    /// Each access makes a subscription of its own. One change holds the ids
    /// of one pass or of one end of a run: a schedule that this machine
    /// fires now in `added`, a schedule whose ``ScheduleState`` changed in
    /// `changed`, and a schedule that this machine does not fire any more in
    /// `removed`. The stream finishes at ``stop()``.
    public nonisolated var changes: AsyncStream<ChangedIDs> {
        broadcaster.subscribe()
    }

    // MARK: - Life

    /// Reads the records of the last process, writes the machines file of
    /// this Mac, follows the reloads of the registry, and makes the first
    /// pass. A firing that was due while the process was down fires in this
    /// pass. A second call does nothing.
    ///
    /// The machines file of this Mac is `<user layer root>/_machines/<id>.json`
    /// with ``machineName`` (``ScheduleMachineFiles``). A write that fails
    /// writes a log record, and the runner starts: the list of the Macs then
    /// has this Mac from the runner, and each other Mac from its own file and
    /// from the schedule files.
    ///
    /// - Throws: The error of the store. The runner then does not start.
    public func start() async throws {
        guard phase == .made else { return }
        let saved = try await store.load()
        records = Dictionary(saved.map { ($0.id, $0) }) { _, last in last }
        phase = .started
        writeMachineFile()
        let (catalogs, reloads) = AsyncStream<AgentCatalog>.makeStream()
        registry.followReloads(into: reloads)
        self.reloads = reloads
        follow = Task { [weak self] in
            for await _ in catalogs {
                await self?.tick()
            }
        }
        await step { runner in await runner.endLiveRuns() }
        await tick()
    }

    /// Makes the pass of each reload that came before the call, then stops
    /// the follow of the reloads and the timer, and waits for the step that
    /// works now. The records stay in the store for the next process. A run
    /// that works goes on, and its result is not recorded: the last result
    /// of its schedule says so, and the next start clears its live run.
    /// ``changes``
    /// finishes after the changes of those passes.
    public func stop() async {
        guard phase != .stopped else { return }
        reloads?.finish()
        // The wait also ends on a cancel of the caller: a pass that a cancel does not end must not
        // hold a host that quits.
        if let follow {
            await TaskEndWait.wait(for: follow)
        }
        phase = .stopped
        timer?.cancel()
        for watcher in runWatchers.values {
            watcher.cancel()
        }
        runWatchers.removeAll()
        await step { runner in await runner.markUnrecordedRuns() }
        broadcaster.finishAll()
    }

    /// Writes the machines file of this Mac. A failure writes a log record,
    /// and the runner goes on.
    private func writeMachineFile() {
        do {
            try ScheduleMachineFiles.write(id: machine, name: machineName, in: registry.localLayers)
        } catch {
            logger.error(
                "\(AgentsTelemetry.LogMessage.scheduleMachineFileNotWritten)",
                metadata: [AgentsTelemetry.LogMetadataKey.errorType: .string(String(describing: type(of: error)))])
        }
    }

    // MARK: - State

    /// Gives the state of one schedule: a schedule of this machine, a
    /// schedule that names no machine, or a schedule of another machine.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The state, or `nil` when the catalog has no such schedule
    ///   with the id, or before the first pass of a schedule of this
    ///   machine.
    public func state(of id: String) -> ScheduleState? {
        currentStates()[id]
    }

    /// Gives the state of each schedule of this machine, of each schedule
    /// that names no machine, and of each schedule of another machine.
    ///
    /// - Returns: The states, sorted by id.
    public func states() -> [ScheduleState] {
        currentStates().values.sorted { $0.id < $1.id }
    }

    /// Gives the state of each schedule of the catalog that this machine
    /// fires and has a record of, of each schedule that names no machine, and
    /// of each schedule of another machine.
    ///
    /// - Returns: The states, by id.
    private func currentStates() -> [String: ScheduleState] {
        let states = registry.scheduleCatalog().definitions.compactMap(currentState(of:))
        return Dictionary(uniqueKeysWithValues: states.map { ($0.id, $0) })
    }

    /// Gives the state of one schedule of the catalog. This machine fires
    /// only a schedule whose `machine` key is this machine, thus only such a
    /// schedule has a record.
    ///
    /// - Parameter definition: The schedule.
    /// - Returns: The state, or `nil` for a schedule of this machine before
    ///   its first pass.
    private func currentState(of definition: ScheduleDefinition) -> ScheduleState? {
        switch definition.machine {
        case machine?:
            records[definition.id].map { ScheduleState(definition: definition, record: $0) }
        case nil:
            ScheduleState(unassigned: definition)
        case _?:
            ScheduleState(otherMachine: definition)
        }
    }

    /// Gives each schedule of the catalog whose `machine` key is this
    /// machine.
    ///
    /// - Returns: The schedules, sorted by id.
    private func ownDefinitions() -> [ScheduleDefinition] {
        registry.scheduleCatalog().definitions.filter { $0.machine == machine }
    }

    // MARK: - The Trash

    /// Deletes the record of each schedule whose file an empty of the Trash
    /// deleted for good (decided, 2026-12-07: the record goes only at the
    /// empty of the Trash). A schedule with a live file of the id, for example
    /// a copy in another layer, keeps its record.
    ///
    /// - Parameter ids: The ids of the deleted schedules.
    public func forgetRecords(of ids: [String]) async {
        await step { runner in await runner.deleteRecords(of: ids) }
    }

    /// Starts a new record for a schedule whose file a restore put back: the
    /// firings of the time in the Trash do not run, and the counts start at
    /// zero.
    ///
    /// - Parameter id: The id of the restored schedule.
    public func renewRecord(of id: String) async {
        await step { runner in await runner.save(ScheduleRecord(id: id, created: runner.clock.now)) }
    }

    /// Deletes the records of the ids that no schedule of the catalog has.
    ///
    /// - Parameter ids: The ids.
    private func deleteRecords(of ids: [String]) async {
        let live = Set(registry.scheduleCatalog().definitions.map(\.id))
        let gone = ids.filter { !live.contains($0) && records[$0] != nil }
        guard !gone.isEmpty else { return }
        for id in gone {
            records[id] = nil
        }
        do {
            try await store.delete(gone)
        } catch {
            logger.error(
                "\(AgentsTelemetry.LogMessage.scheduleRecordNotDeleted)",
                metadata: [
                    AgentsTelemetry.LogMetadataKey.scheduleID: .string(gone.joined(separator: ",")),
                    AgentsTelemetry.LogMetadataKey.errorType: .string(String(describing: type(of: error)))
                ])
        }
    }

    // MARK: - Steps

    /// Makes one pass: reads the catalog, and fires each schedule of this
    /// machine that is due at the current time.
    func tick() async {
        await step { runner in await runner.pass() }
    }

    /// Runs `body` after the step before it ends.
    ///
    /// - Parameter body: The step.
    /// - Returns: The value of the step.
    @discardableResult
    private func step<Value: Sendable>(
        _ body: @escaping @Sendable (isolated ScheduleRunner) async -> Value
    ) async -> Value {
        let previous = lastStep
        let current = Task {
            await previous?.value
            return await body(self)
        }
        lastStep = Task { _ = await current.value }
        return await current.value
    }

    /// Clears the live run of each record: the run did not outlive the last
    /// process. Its last result tells that the result of the run was not
    /// recorded, also when the last process ended with no ``stop()``.
    private func endLiveRuns() async {
        for var record in records.values where record.liveRunID != nil {
            record.liveRunID = nil
            record.lastResult = Self.unrecordedResult(firing: record.runCount)
            await save(record)
        }
    }

    /// Gives the last result of each schedule whose run works at the stop:
    /// the result of that run is not recorded. The live run stays in the
    /// record until the next start.
    private func markUnrecordedRuns() async {
        for var record in records.values where record.liveRunID != nil {
            record.lastResult = Self.unrecordedResult(firing: record.runCount)
            await save(record)
        }
    }

    /// Gives the last result of a firing whose run worked when its process
    /// stopped.
    ///
    /// - Parameter number: The number of the firing.
    /// - Returns: The text, as a person reads it.
    static func unrecordedResult(firing number: Int) -> String {
        "No result: the process stopped while the run of firing \(number) worked, thus its result was not recorded."
    }

    /// Reads the catalog, marks the pause and the resume of each schedule,
    /// fires each schedule that is due, publishes the changes, and sets the
    /// timer again.
    private func pass() async {
        guard phase == .started else { return }
        let now = clock.now
        let definitions = ownDefinitions()
        await markPauses(of: definitions, at: now)
        for definition in definitions {
            await fireIfDue(definition, at: now)
        }
        publishChanges()
        rearm()
    }

    /// Makes the record of each new schedule of this machine, and marks the
    /// pause and the resume of each record.
    ///
    /// A schedule fires here while it is on and its `machine` key is this
    /// machine. The firings while it does not fire here do not run later.
    ///
    /// - Parameters:
    ///   - definitions: The schedules of this machine.
    ///   - now: The current time.
    private func markPauses(of definitions: [ScheduleDefinition], at now: Date) async {
        let firing = Set(definitions.filter(\.isEnabled).map(\.id))
        for definition in definitions where records[definition.id] == nil {
            await save(ScheduleRecord(id: definition.id, created: now))
        }
        for var record in records.values {
            let isFiring = firing.contains(record.id)
            if !isFiring, record.pausedAt == nil {
                record.pausedAt = now
            } else if isFiring, record.pausedAt != nil {
                record.pausedAt = nil
                record.resumedAt = now
            } else {
                continue
            }
            await save(record)
        }
    }

    /// Fires one schedule when it is active and its next firing is due.
    ///
    /// The missed count gets the other firings after the due firing, up to
    /// the current time and the `until` time. A firing while the previous
    /// run works is skipped.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - now: The current time.
    private func fireIfDue(_ definition: ScheduleDefinition, at now: Date) async {
        guard var record = records[definition.id] else { return }
        let state = ScheduleState(definition: definition, record: record)
        guard state.state == .active, let due = state.nextFiring, due <= now else { return }
        let missed = definition.schedule.firingCount(
            after: due, through: min(now, definition.until ?? now), anchor: record.created,
            timeZone: definition.timeZone)
        record.missedCount += missed
        record.lastFiring = now
        let isSkipped = record.liveRunID != nil
        let number = isSkipped ? record.runCount : record.runCount + 1
        if missed > 0 {
            log(
                AgentsTelemetry.LogMessage.scheduleMissed, id: record.id, firing: number,
                reason: Self.missedReason(missed))
        }
        guard !isSkipped else {
            record.skippedCount += 1
            log(
                AgentsTelemetry.LogMessage.scheduleSkipped, id: record.id, firing: number,
                reason: "the run of firing \(number) still works")
            await save(record)
            return
        }
        await startFiring(definition, record: record, number: number)
    }

    /// Counts one firing that starts a run, saves the record, and starts the
    /// run through the seam of the host. The pass and ``startNow(_:)`` fire
    /// with it; the pass sets the time of the firing before, and a start now
    /// does not move the schedule.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - record: The record of the schedule, with the other changes of the
    ///     firing.
    ///   - number: The number of the firing.
    /// - Returns: What the start did.
    @discardableResult
    private func startFiring(
        _ definition: ScheduleDefinition, record: ScheduleRecord, number: Int
    ) async -> ScheduleFiringStart {
        var record = record
        record.runCount = number
        await save(record)
        return await startRun(of: definition, firing: number)
    }

    /// Gives the reason of the record of missed firings.
    ///
    /// - Parameter count: The count of the missed firings.
    /// - Returns: The text. It names a count only.
    private static func missedReason(_ count: Int) -> String {
        let firings = count == 1 ? "1 firing was" : "\(count) firings were"
        return "\(firings) missed while the process was down or the computer slept"
    }

    /// Starts the run of one firing through the seam of the host, and
    /// records the run or the reason that it did not start.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - number: The number of the firing.
    /// - Returns: What the start did.
    @discardableResult
    private func startRun(of definition: ScheduleDefinition, firing number: Int) async -> ScheduleFiringStart {
        let start = await starter.start(definition, firing: number)
        guard var record = records[definition.id] else { return start }
        switch start {
        case .started(let run):
            record.liveRunID = run.id
            log(
                AgentsTelemetry.LogMessage.scheduleFired, id: record.id, firing: number,
                metadata: [AgentsTelemetry.LogMetadataKey.runID: .string(run.id.description)])
            watch(run, of: definition.id)
        case .failed(let reason):
            record.lastResult = reason
            log(
                AgentsTelemetry.LogMessage.scheduleStartFailed, id: record.id, firing: number,
                metadata: [AgentsTelemetry.LogMetadataKey.scheduleFailure: .string(reason)])
        }
        await save(record)
        return start
    }

    /// Waits for the end of a run, and then records its result.
    ///
    /// - Parameters:
    ///   - run: The run.
    ///   - id: The id of the schedule.
    private func watch(_ run: ScheduleFiringRun, of id: String) {
        runWatchers[id] = Task { [weak self] in
            let result = await run.result()
            guard !Task.isCancelled else { return }
            await self?.step { runner in await runner.record(result: result, of: run, id: id) }
        }
    }

    /// Records the result of the run of the last firing, and publishes the
    /// change.
    ///
    /// - Parameters:
    ///   - result: The result of the run.
    ///   - run: The run.
    ///   - id: The id of the schedule.
    private func record(result: String, of run: ScheduleFiringRun, id: String) async {
        runWatchers[id] = nil
        guard phase == .started, var record = records[id], record.liveRunID == run.id else { return }
        record.liveRunID = nil
        record.lastResult = result
        await save(record)
        publishChanges()
    }

    /// Keeps a record, and saves it in the store. A record that the store
    /// cannot save is logged: the runner goes on, and the next save of the
    /// record writes it in full.
    ///
    /// - Parameter record: The record.
    private func save(_ record: ScheduleRecord) async {
        records[record.id] = record
        do {
            try await store.save(record)
        } catch {
            logger.error(
                "\(AgentsTelemetry.LogMessage.scheduleRecordNotSaved)",
                metadata: [
                    AgentsTelemetry.LogMetadataKey.scheduleID: .string(record.id),
                    AgentsTelemetry.LogMetadataKey.errorType: .string(String(describing: type(of: error)))
                ])
        }
    }

    // MARK: - Changes

    /// Gives the ids of each schedule whose state changed since the last
    /// change, to each subscriber of ``changes``.
    private func publishChanges() {
        let current = currentStates()
        let added = current.keys.filter { published[$0] == nil }
        let changed = current.filter { id, state in published[id].map { $0 != state } ?? false }.keys
        let removed = published.keys.filter { current[$0] == nil }
        for state in current.values where state.state == .ended && published[state.id]?.state != .ended {
            log(
                AgentsTelemetry.LogMessage.scheduleEnded, id: state.id, firing: state.runCount,
                reason: state.endReason)
        }
        published = current
        guard !(added.isEmpty && changed.isEmpty && removed.isEmpty) else { return }
        broadcaster.publish(ChangedIDs(added: added.sorted(), changed: changed.sorted(), removed: removed.sorted()))
    }

    // MARK: - Telemetry

    /// Writes one record of a schedule. A record names the schedule, the
    /// firing and the reason: never the prompt of the schedule, and never
    /// the result of a run.
    ///
    /// - Parameters:
    ///   - message: The message.
    ///   - id: The id of the schedule.
    ///   - number: The number of the firing.
    ///   - reason: The reason that the package writes, or `nil`.
    ///   - metadata: More values of the record: ids and the reason of a
    ///     failed start.
    private func log(
        _ message: String, id: String, firing number: Int, reason: String? = nil, metadata: Logger.Metadata = [:]
    ) {
        var values = metadata
        values[AgentsTelemetry.LogMetadataKey.scheduleID] = .string(id)
        values[AgentsTelemetry.LogMetadataKey.scheduleFiring] = .stringConvertible(number)
        if let reason {
            values[AgentsTelemetry.LogMetadataKey.scheduleReason] = .string(reason)
        }
        logger.info("\(message)", metadata: values)
    }

    // MARK: - Timer

    /// Sets the timer to the earliest next firing of the active schedules,
    /// at most ``maximumWait`` from now. With no next firing, no timer
    /// waits: a reload makes the next pass.
    private func rearm() {
        timer?.cancel()
        timer = nil
        guard phase == .started, let earliest = currentStates().values.compactMap(\.nextFiring).min() else {
            return
        }
        let clock = clock
        let deadline = min(earliest, clock.now.addingTimeInterval(Self.maximumWait))
        timer = Task { [weak self] in
            do {
                try await clock.sleep(until: deadline)
            } catch {
                return
            }
            await self?.tick()
        }
    }
}

// MARK: - Start now

/// What ``ScheduleRunner/startNow(_:)`` did: the answer of `start schedule`.
enum ScheduleStartNow: Sendable, Equatable {
    /// The firing started a run.
    case started(runID: ULID, firing: Int)

    /// The firing could not start a run. The reason is the last result of
    /// the schedule now.
    case failed(firing: Int, reason: String)

    /// The run of an earlier firing works now, thus nothing started.
    case running(ULID)

    /// The schedule has ended on this machine, thus nothing started.
    case ended(ScheduleEnd)

    /// This machine does not fire the schedule: the schedule names another
    /// machine or no machine, or no schedule has the id, or the runner is not
    /// started.
    case notOnThisMachine
}

extension ScheduleRunner {
    /// Fires one schedule of this machine now, one time, through the seam of
    /// the host: the work of `start schedule`.
    ///
    /// A paused schedule fires too, because a person asked for the run. The
    /// firing counts in the run count, as each firing does, and its run and
    /// its result go into the record. It does not move the schedule: the next
    /// firing stays where it was. An ended schedule, and a schedule whose run
    /// works now, start nothing. Only this machine fires its schedules, thus a
    /// schedule of another machine starts nothing here.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: What the call did.
    func startNow(_ id: String) async -> ScheduleStartNow {
        await step { runner in await runner.fireNow(id) }
    }

    /// Gives the end of one schedule of this machine, from its file and its
    /// record (``ScheduleEnd/of(_:record:)``). The refusal of
    /// `enable schedule` reads it, because only the record knows a reached
    /// `count`.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The end, or `nil` when the schedule fires again, when this
    ///   machine does not fire it, or before its first pass.
    func end(of id: String) -> ScheduleEnd? {
        guard let definition = ownDefinitions().first(where: { $0.id == id }), let record = records[id] else {
            return nil
        }
        return ScheduleEnd.of(definition, record: record)
    }

    /// Fires one schedule now: the step of ``startNow(_:)``.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: What the call did.
    private func fireNow(_ id: String) async -> ScheduleStartNow {
        guard phase == .started, let definition = ownDefinitions().first(where: { $0.id == id }),
            let record = records[id]
        else {
            return .notOnThisMachine
        }
        if let end = ScheduleEnd.of(definition, record: record) {
            return .ended(end)
        }
        if let live = record.liveRunID {
            return .running(live)
        }
        let number = record.runCount + 1
        let start = await startFiring(definition, record: record, number: number)
        publishChanges()
        switch start {
        case .started(let run):
            return .started(runID: run.id, firing: number)
        case .failed(let reason):
            return .failed(firing: number, reason: reason)
        }
    }
}
