import ULID

/// Starts the run of one firing of a schedule: the seam of the host.
///
/// ``ScheduleRunner`` calls it for each firing that is due on this machine.
/// A new root session starts in the folder of the schedule, with its agent
/// and its prompt, and the run comes back. The result also goes as mail to
/// the `notify` session of the schedule when that session is open. A host
/// gives ``ScheduleSessionStarter``, which does these steps through a
/// ``ScheduleSessionHost``. The scheduler records the result in the
/// ``ScheduleRecord`` of the schedule.
public protocol ScheduleFiringStarter: Sendable {
    /// Starts the run of one firing.
    ///
    /// - Parameters:
    ///   - definition: The schedule: its agent, its prompt, its folder, its
    ///     layer and its `notify` session.
    ///   - number: The number of the firing on this machine, from 1.
    /// - Returns: The run, or why no run started.
    func start(_ definition: ScheduleDefinition, firing number: Int) async -> ScheduleFiringStart
}

/// What the start of one firing did.
public enum ScheduleFiringStart: Sendable {
    /// The firing started the run.
    case started(ScheduleFiringRun)

    /// The firing could not start a run, with the reason as a person reads
    /// it. The reason becomes the last result of the schedule.
    case failed(String)
}

/// The run of one firing.
public struct ScheduleFiringRun: Sendable {
    /// The id of the run.
    public let id: ULID

    /// Waits for the end of the run, and gives its result as a person reads
    /// it: the final text of the run, or why it failed.
    public let result: @Sendable () async -> String

    /// Makes the run of one firing.
    ///
    /// - Parameters:
    ///   - id: The id of the run.
    ///   - result: Waits for the end of the run, and gives its result.
    public init(id: ULID, result: @escaping @Sendable () async -> String) {
        self.id = id
        self.result = result
    }
}
