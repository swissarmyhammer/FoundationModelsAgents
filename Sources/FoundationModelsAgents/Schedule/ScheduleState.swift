import Foundation
import ULID

/// The state of one schedule on this machine: its file and its record, read
/// together.
///
/// The stored fields come from the ``ScheduleRecord``: ``lastFiring``,
/// ``lastResult``, ``liveRunID``, ``runCount``, ``skippedCount`` and
/// ``missedCount``. The derived fields come from the definition and the
/// record, and are never stored: ``state``, ``endReason`` and
/// ``nextFiring``.
public struct ScheduleState: Sendable, Equatable {
    /// Whether a schedule fires.
    public enum Status: Sendable, Equatable {
        /// The schedule fires on its schedule.
        case active

        /// The `enabled` key of the file is `false`: the schedule does not
        /// fire until it is turned on.
        case paused

        /// The schedule does not fire again: its `until` time, its `count`,
        /// or its one time is past.
        case ended

        /// The schedule names no machine, thus no Mac fires it.
        /// ``ScheduleState/machineReason`` tells how to fire it.
        case unassigned

        /// The schedule names another machine, thus this Mac does not fire
        /// it. ``ScheduleState/machineReason`` tells that another Mac fires
        /// it. A run that worked here when the schedule moved goes on to its
        /// end on this Mac: the move only pauses the record.
        case otherMachine
    }

    /// The id of the schedule: the name of its folder.
    public let id: String

    /// Whether the schedule fires. An ended schedule is ended also when its
    /// file turns it off.
    public let state: Status

    /// Why the schedule ended, or `nil` while it has not ended.
    public let endReason: String?

    /// Why this Mac does not fire the schedule, as a person reads it: the
    /// schedule names no machine, or it names another machine. `nil` when it
    /// names this machine.
    public let machineReason: String?

    /// The time of the next firing of an active schedule, or `nil` for a
    /// paused or an ended schedule. A time that is not later than the
    /// current time is a firing that is due now.
    public let nextFiring: Date?

    /// The time of the last firing, or `nil` before the first firing.
    public let lastFiring: Date?

    /// The result of the last run that ended, or why the last firing could
    /// not start a run.
    public let lastResult: String?

    /// The run of the firing that works now, or `nil`.
    public let liveRunID: ULID?

    /// The count of firings that started a run, or that tried to.
    public let runCount: Int

    /// The count of firings that were skipped, because the run of the
    /// previous firing still worked.
    public let skippedCount: Int

    /// The count of firings that were missed while the process was down or
    /// the computer slept.
    public let missedCount: Int

    /// Reads a definition and its record together.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - record: What occurred to the schedule on this machine.
    init(definition: ScheduleDefinition, record: ScheduleRecord) {
        let end = ScheduleEnd.of(definition, record: record)
        id = definition.id
        state = Self.status(of: definition, end: end)
        endReason = end?.reason(in: definition.timeZone)
        machineReason = nil
        nextFiring = state == .active ? record.nextFiring(of: definition) : nil
        lastFiring = record.lastFiring
        lastResult = record.lastResult
        liveRunID = record.liveRunID
        runCount = record.runCount
        skippedCount = record.skippedCount
        missedCount = record.missedCount
    }

    /// Reads a schedule that names no machine. No Mac fires it, thus no Mac
    /// has a record of it.
    ///
    /// The reason names the one call that moves the schedule to this Mac:
    /// `edit schedule` with `machine: "this"`. The id of a machine is opaque,
    /// thus the text never shows it.
    ///
    /// - Parameter definition: The schedule.
    init(unassigned definition: ScheduleDefinition) {
        self.init(notFiredHere: definition, state: .unassigned, reason: Self.unassignedReason)
    }

    /// Reads a schedule that names another machine. This Mac does not fire
    /// it, thus this Mac has no record of it.
    ///
    /// The reason is ``otherMachineReason(named:)`` with the `machineName`
    /// of the file. The id of a machine is opaque, thus the text never shows
    /// it.
    ///
    /// - Parameter definition: The schedule.
    init(otherMachine definition: ScheduleDefinition) {
        self.init(
            notFiredHere: definition, state: .otherMachine,
            reason: Self.otherMachineReason(named: definition.machineName))
    }

    /// Reads a schedule that this Mac does not fire: it has no record here,
    /// no next firing and no counts.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - state: Why this Mac does not fire it.
    ///   - reason: The text of ``machineReason``.
    private init(notFiredHere definition: ScheduleDefinition, state: Status, reason: String) {
        id = definition.id
        self.state = state
        endReason = nil
        machineReason = reason
        nextFiring = nil
        lastFiring = nil
        lastResult = nil
        liveRunID = nil
        runCount = 0
        skippedCount = 0
        missedCount = 0
    }

    /// Why no Mac fires a schedule that names no machine, as a person reads
    /// it. A user interface shows it, thus it holds no hint for a model: the
    /// tool line adds ``moveToThisMac(id:)``. The id of a machine is opaque,
    /// thus the text never shows it.
    static let unassignedReason = "No Mac is set to run this schedule."

    /// Gives the one call that moves a schedule to this Mac, as a model reads
    /// it: the field `update` of the group `schedules` with
    /// `machine: "this"`. The tool line of a schedule that this Mac does not
    /// fire (`SchedulesToolText.machine(of:)`) and the refusal of a start
    /// give it.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The sentence.
    static func moveToThisMac(id: String) -> String {
        "To fire it on this Mac, "
            + GroupCorrection.use(
                "update(input: {id: \(GroupCorrection.quoted(id)), machine: "
                    + "\(GroupCorrection.quoted(ScheduleDefinitionRules.thisMachineWord))})",
                in: GroupCorrection.schedules)
    }

    /// Why this Mac does not fire a schedule that names another machine, as
    /// a person reads it, when the name of that Mac is not known. A user
    /// interface shows it, thus it holds no hint for a model. The id of a
    /// machine is opaque, thus the text never shows it.
    static let otherMachineReason = "on another Mac"

    /// Gives why this Mac does not fire a schedule that names another
    /// machine, as a person reads it: ``otherMachineReason``, with the
    /// display name of that Mac when it is known. The text holds nothing
    /// more (decided 2026-12-08).
    ///
    /// - Parameter name: The display name of the other Mac, or `nil`.
    /// - Returns: `on another Mac (<name>)`, or `on another Mac`.
    static func otherMachineReason(named name: String?) -> String {
        name.map { "\(otherMachineReason) (\($0))" } ?? otherMachineReason
    }

    /// Gives whether a schedule fires. An end wins over the `enabled` key.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - end: The end of the schedule, or `nil`.
    /// - Returns: The status.
    private static func status(of definition: ScheduleDefinition, end: ScheduleEnd?) -> Status {
        guard end == nil else {
            return .ended
        }
        return definition.isEnabled ? .active : .paused
    }
}

extension ScheduleRecord {
    /// Gives the next firing of `definition` on this machine: the first
    /// firing after the last firing, after the time that the schedule fired
    /// here again, and after the first sight of the schedule.
    ///
    /// The `until` time and the `count` do not limit it: ``ScheduleEnd``
    /// reads them.
    ///
    /// - Parameter definition: The schedule of the record.
    /// - Returns: The time, or `nil` when the schedule does not fire again.
    func nextFiring(of definition: ScheduleDefinition) -> Date? {
        definition.schedule.next(after: firingBase, anchor: created, timeZone: definition.timeZone)
    }

    /// The time after which this machine fires the schedule: the latest of
    /// the first sight, the last firing and the resume.
    var firingBase: Date {
        max(created, lastFiring ?? created, resumedAt ?? created)
    }
}
