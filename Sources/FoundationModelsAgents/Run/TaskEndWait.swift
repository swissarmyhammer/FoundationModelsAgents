import Synchronization

/// The wait of a stop for the end of a task: it ends when the task ends, or
/// when the task of the caller is cancelled.
///
/// `await task.value` does not end on a cancel of the caller. A stop that
/// waits so for a task that a cancel does not end, for example a reload in a
/// coordinated read, waits for ever. A host quits, or closes a project,
/// through such a stop.
enum TaskEndWait {
    /// Cancels `task`, then waits as ``wait(for:)`` does.
    ///
    /// - Parameter task: The task to cancel and to wait for.
    static func cancelAndWait<Success: Sendable>(for task: Task<Success, Never>) async {
        task.cancel()
        await wait(for: task)
    }

    /// Waits until `task` ends, or until the task of the caller is
    /// cancelled.
    ///
    /// - Parameter task: The task to wait for.
    static func wait<Success: Sendable>(for task: Task<Success, Never>) async {
        let waiter = Waiter()
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                guard waiter.hold(continuation) else { return }
                Task {
                    _ = await task.value
                    waiter.resume()
                }
            }
        } onCancel: {
            waiter.resume()
        }
    }

    /// The one continuation of a wait, which the first of the end of the
    /// task and the cancel resumes.
    private final class Waiter: Sendable {
        /// The continuation, and `true` after the first resume.
        private struct State {
            var continuation: CheckedContinuation<Void, Never>?
            var isResumed = false
        }

        /// The state.
        private let state = Mutex(State())

        /// Keeps the continuation until a resume.
        ///
        /// - Parameter continuation: The continuation.
        /// - Returns: `false` when a cancel came first: the call resumed the
        ///   continuation at once.
        func hold(_ continuation: CheckedContinuation<Void, Never>) -> Bool {
            let isResumed = state.withLock { state -> Bool in
                if !state.isResumed {
                    state.continuation = continuation
                }
                return state.isResumed
            }
            if isResumed {
                continuation.resume()
            }
            return !isResumed
        }

        /// Resumes the continuation, one time.
        func resume() {
            let continuation = state.withLock { state -> CheckedContinuation<Void, Never>? in
                state.isResumed = true
                defer { state.continuation = nil }
                return state.continuation
            }
            continuation?.resume()
        }
    }
}
