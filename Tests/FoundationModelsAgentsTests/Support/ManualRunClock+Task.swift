import FoundationModelsExtras

extension ManualRunClock {
    /// Holds the caller until at least `count` waits on the clock did not
    /// end, or until `task` ends. Thus a task that ends before its timer
    /// waits on this clock cannot make the test wait for ever.
    ///
    /// The call starts two tasks. One task waits for the waits on the clock,
    /// and one task waits for the result of `task`. Neither task cancels
    /// `task`. The second task ends when `task` ends, which the test awaits
    /// later. When the result is known, the call cancels the task that
    /// waits on the clock, thus that task does not stay after the call. The
    /// cancel ends that wait when `ManualRunClock.waitForSleepers(atLeast:)`
    /// of Extras ends at a cancel (asked of Extras).
    ///
    /// - Parameters:
    ///   - count: The number of waits.
    ///   - task: The task that must start the waits, or start the work that
    ///     starts them.
    /// - Returns: `true` when the waits came, `false` when `task` ended
    ///   first.
    func waitForSleepers<Success: Sendable, Failure: Error>(
        atLeast count: Int, orEndOf task: Task<Success, Failure>
    ) async -> Bool {
        let (outcomes, outcome) = AsyncStream.makeStream(of: Bool.self)
        defer { outcome.finish() }
        let sleepersWaiter = Task {
            await self.waitForSleepers(atLeast: count)
            outcome.yield(true)
        }
        Task {
            _ = await task.result
            outcome.yield(false)
        }
        var firstOutcome = outcomes.makeAsyncIterator()
        let result = await firstOutcome.next() ?? false
        sleepersWaiter.cancel()
        return result
    }
}
