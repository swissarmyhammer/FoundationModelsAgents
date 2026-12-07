import Foundation

/// Why a schedule has ended.
///
/// ``of(schedule:until:at:)`` reads the file alone. The file has no clock,
/// thus the check takes the current time as a parameter. ``of(_:record:)``
/// reads the file and the ``ScheduleRecord`` of this machine, which also
/// gives the end of a `count`. A schedule that has ended does not fire
/// again, and `ScheduleWriter` refuses to turn it on until an edit of
/// `until`, `count` or `schedule` makes it active again.
enum ScheduleEnd: Sendable, Equatable {
    /// The schedule fires one time, and that time is not later than the
    /// current time.
    case oneTimePassed(Date)

    /// The `until` time of the schedule is not later than the current time.
    case untilPassed(Date)

    /// The next firing of the schedule on this machine is later than its
    /// `until` time: the end that the scheduler reads from the record.
    case untilReached(Date)

    /// The schedule ran its `count` of firings on this machine.
    case countReached(Int)

    /// The recurring schedule has no next firing.
    case noNextFiring

    /// Gives why a schedule has ended at `now`, from its file alone.
    ///
    /// - Parameters:
    ///   - schedule: When the schedule fires.
    ///   - until: The `until` time of the schedule, or `nil`.
    ///   - now: The current time.
    /// - Returns: The end, or `nil` when the file shows no end.
    static func of(schedule: AgentScheduleSpec, until: Date?, at now: Date) -> ScheduleEnd? {
        if let end = oneTimeEnd(of: schedule, at: now) {
            return end
        }
        if let until, until <= now {
            return .untilPassed(until)
        }
        // The end of a `count` needs the run count of this machine, which
        // the file does not hold: `of(_:record:)` gives it.
        return nil
    }

    /// Gives the end of a one-time schedule whose time is not later than
    /// `date`. The file check reads the current time; the record check reads
    /// the time after which this machine fires the schedule.
    ///
    /// - Parameters:
    ///   - schedule: When the schedule fires.
    ///   - date: The time to compare.
    /// - Returns: The end, or `nil` for a recurring schedule or a later time.
    private static func oneTimeEnd(of schedule: AgentScheduleSpec, at date: Date) -> ScheduleEnd? {
        guard case .once(let time) = schedule, time <= date else {
            return nil
        }
        return .oneTimePassed(time)
    }

    /// Gives why the schedule has ended, as a person reads it.
    ///
    /// - Parameter timeZone: The time zone of the schedule, for a time.
    /// - Returns: The reason, for example `its 'until' time
    ///   2027-01-01T00:00:00Z is past`.
    func reason(in timeZone: TimeZone) -> String {
        switch self {
        case .oneTimePassed(let time):
            "its one-time time \(AgentScheduleSpec.formatted(time, in: timeZone)) is past"
        case .untilPassed(let until):
            "its 'until' time \(AgentScheduleSpec.formatted(until, in: timeZone)) is past"
        case .untilReached(let until):
            "its next firing is later than its 'until' time \(AgentScheduleSpec.formatted(until, in: timeZone))"
        case .countReached(let count):
            "it ran its 'count' of \(count) firing\(count == 1 ? "" : "s")"
        case .noNextFiring:
            "its schedule has no next firing"
        }
    }

    /// Gives why a schedule has ended on this machine, from its file and its
    /// record.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - record: What occurred to the schedule on this machine.
    /// - Returns: The end, or `nil` when the schedule fires again.
    static func of(_ definition: ScheduleDefinition, record: ScheduleRecord) -> ScheduleEnd? {
        if let count = definition.count, record.runCount >= count {
            return .countReached(count)
        }
        if let end = oneTimeEnd(of: definition.schedule, at: record.firingBase) {
            return end
        }
        guard let next = record.nextFiring(of: definition) else {
            return .noNextFiring
        }
        if let until = definition.until, next > until {
            return .untilReached(until)
        }
        return nil
    }
}
