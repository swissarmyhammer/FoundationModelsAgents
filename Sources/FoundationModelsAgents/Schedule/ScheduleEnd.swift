import Foundation

/// Why a schedule has ended, as its file alone shows it.
///
/// The file has no clock, thus the check takes the current time as a
/// parameter. A schedule that has ended does not fire again, and
/// `ScheduleWriter` refuses to turn it on until an edit of `until`, `count`
/// or `schedule` makes it active again.
enum ScheduleEnd: Sendable, Equatable {
    /// The schedule fires one time, and that time is not later than the
    /// current time.
    case oneTimePassed(Date)

    /// The `until` time of the schedule is not later than the current time.
    case untilPassed(Date)

    /// Gives why a schedule has ended at `now`, from its file alone.
    ///
    /// - Parameters:
    ///   - schedule: When the schedule fires.
    ///   - until: The `until` time of the schedule, or `nil`.
    ///   - now: The current time.
    /// - Returns: The end, or `nil` when the file shows no end.
    static func of(schedule: AgentScheduleSpec, until: Date?, at now: Date) -> ScheduleEnd? {
        if case .once(let time) = schedule, time <= now {
            return .oneTimePassed(time)
        }
        if let until, until <= now {
            return .untilPassed(until)
        }
        // S3 hook: a `count` end needs the run count of the schedule on this
        // machine, and only the state store of S3 holds it; the file alone
        // cannot show it. S3 adds a case for it, and a run count parameter
        // here.
        return nil
    }
}
