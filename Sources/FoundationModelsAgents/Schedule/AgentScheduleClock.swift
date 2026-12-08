import Foundation

/// The time source of ``ScheduleRunner``.
public protocol AgentScheduleClock: Sendable {
    /// The current time.
    var now: Date { get }

    /// Waits until `deadline`.
    ///
    /// - Parameter deadline: The time to wake.
    /// - Throws: `CancellationError` when the task is cancelled.
    func sleep(until deadline: Date) async throws
}

/// The clock of the system. A wait counts the time that the computer
/// sleeps, thus a firing that was due in the sleep runs on wake.
public struct SystemScheduleClock: AgentScheduleClock {
    /// Makes the clock.
    public init() {}

    /// The current time.
    public var now: Date { Date() }

    /// Waits until `deadline` on the continuous clock.
    ///
    /// - Parameter deadline: The time to wake.
    /// - Throws: `CancellationError` when the task is cancelled.
    public func sleep(until deadline: Date) async throws {
        let seconds = max(0, deadline.timeIntervalSinceNow)
        try await Task.sleep(for: .seconds(seconds), clock: .continuous)
    }
}
