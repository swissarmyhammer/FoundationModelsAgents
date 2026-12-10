import Synchronization

/// The builds of one registry that started and did not end.
///
/// A search waits here for each reload that is in progress, thus it does not
/// give an older catalog than a change that its caller knows.
final class AgentBuildProgress: Sendable {
    /// A caller that waits for some builds.
    private struct Waiter {
        /// The numbers of the builds that did not end.
        var builds: Set<Int>

        /// Ends the stream that the caller reads.
        let end: AsyncStream<Void>.Continuation
    }

    /// The state that the lock guards.
    private struct State {
        /// The number of the last build that started.
        var last: Int

        /// The numbers of the builds in progress.
        var running: Set<Int> = []

        /// The callers that wait.
        var waiters: [Waiter] = []
    }

    /// The state.
    private let state: Mutex<State>

    /// The number before the number of the first build.
    private let initial: Int

    /// Makes the progress of a registry with no build.
    ///
    /// - Parameter number: The number before the number of the first build.
    init(after number: Int) {
        state = Mutex(State(last: number))
        initial = number
    }

    /// `true` after the first build began: the host called `load()`.
    var hasBegun: Bool {
        state.withLock { $0.last != initial }
    }

    /// The count of the callers that wait.
    var waiterCount: Int {
        state.withLock { $0.waiters.count }
    }

    /// Starts a build.
    ///
    /// - Returns: The number of the build, larger than each number before.
    func begin() -> Int {
        state.withLock { state in
            state.last += 1
            state.running.insert(state.last)
            return state.last
        }
    }

    /// Ends a build, and releases each caller that waits for no other build.
    ///
    /// - Parameter number: The number of the build.
    func end(_ number: Int) {
        let released = state.withLock { state in
            state.running.remove(number)
            for index in state.waiters.indices {
                state.waiters[index].builds.remove(number)
            }
            let released = state.waiters.filter(\.builds.isEmpty)
            state.waiters.removeAll(where: \.builds.isEmpty)
            return released
        }
        for waiter in released {
            waiter.end.finish()
        }
    }

    /// Waits for each build that is in progress now. A build that starts later
    /// does not make the wait longer. The wait has no time limit.
    ///
    /// - Throws: `CancellationError` when the task of the caller is cancelled.
    func wait() async throws {
        let ended = state.withLock { state -> AsyncStream<Void>? in
            guard !state.running.isEmpty else { return nil }
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            state.waiters.append(Waiter(builds: state.running, end: continuation))
            return stream
        }
        if let ended {
            for await _ in ended {}
        }
        try Task.checkCancellation()
    }
}
