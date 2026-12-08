import FoundationModelsExtras

extension ManualRunClock {
    /// Holds the caller until at least `count` waits on the clock did not
    /// end, or until `task` ends. Thus a task that ends before its timer
    /// waits on this clock cannot make the test wait for ever.
    ///
    /// The call starts two tasks. One task waits for the waits on the clock,
    /// and one task waits for the result of `task`. Neither task cancels
    /// `task`. The second task ends when `task` ends.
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
        Task {
            await self.waitForSleepers(atLeast: count)
            outcome.yield(true)
        }
        Task {
            _ = await task.result
            outcome.yield(false)
        }
        var firstOutcome = outcomes.makeAsyncIterator()
        return await firstOutcome.next() ?? false
    }
}
