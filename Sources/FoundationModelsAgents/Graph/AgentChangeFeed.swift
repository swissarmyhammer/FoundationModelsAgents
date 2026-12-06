import FoundationModelsExtras

/// Appends the changes of one noun to a change log of the `agents` endpoint,
/// in the order that they occurred (EXTRAS-9 rule 9).
///
/// The registry has one feed for the catalog, and its
/// ``AgentScheduleDirectory`` has one feed for the schedules. A scheduler
/// queues the change of a task in the same step that changes the task.
///
/// The registry swaps a build in under a lock, and ``ChangeLog`` is an
/// actor, thus the swap cannot append the change itself. The swap queues
/// the change here under its lock, thus the queue holds the changes in the
/// order of the swaps, and one task appends them in that order. Each call
/// of ``enqueue(_:)`` gives a stream that ends when the change is in the
/// log: the build that swapped the change in waits for it with
/// ``wait(for:)``, thus after `reload()` returns, the cursor of the log is
/// the cursor of its change.
///
/// The task holds the stream of the queue and the change log, and never the
/// feed. The `deinit` of the feed finishes the queue and cancels the task.
final class AgentChangeFeed: Sendable {
    /// One change in the queue, and the signal that ends when the change is
    /// in the log.
    private struct Pending: Sendable {
        /// The change.
        fileprivate let change: ChangedIDs

        /// The continuation of the stream that ``enqueue(_:)`` gave for the
        /// change.
        fileprivate let appended: AsyncStream<Void>.Continuation
    }

    /// The continuation of the queue.
    private let queue: AsyncStream<Pending>.Continuation

    /// The task that appends each queued change to the log.
    private let task: Task<Void, Never>

    /// Starts to feed a change log.
    ///
    /// - Parameter changeLog: The change log that gets each queued change.
    init(changeLog: ChangeLog<ChangedIDs>) {
        let (stream, queue) = AsyncStream<Pending>.makeStream()
        self.queue = queue
        task = Task {
            for await pending in stream {
                await changeLog.append(pending.change)
                pending.appended.finish()
            }
        }
    }

    /// Finishes the queue and cancels the task.
    deinit {
        queue.finish()
        task.cancel()
    }

    /// Queues one change. The caller holds the lock or the actor of the state
    /// that changed, thus the log takes the changes in the order of the state.
    ///
    /// - Parameter change: The change.
    /// - Returns: A stream that ends when the change is in the log.
    func enqueue(_ change: ChangedIDs) -> AsyncStream<Void> {
        let (appended, signal) = AsyncStream<Void>.makeStream()
        if case .terminated = queue.yield(Pending(change: change, appended: signal)) {
            signal.finish()
        }
        return appended
    }

    /// Waits until a stream of ``enqueue(_:)`` ends, whether or not the task
    /// of the caller is cancelled.
    ///
    /// The iteration of a stream ends at once on a cancelled task. Thus the
    /// iteration runs on a task of its own, which the cancellation of the
    /// caller does not reach, and the caller waits for its value. The stream
    /// ends when the feed appends the change, thus the task ends.
    ///
    /// - Parameter appended: The stream that ends when the change is in the
    ///   change log.
    static func wait(for appended: AsyncStream<Void>) async {
        await Task { for await _ in appended {} }.value
    }
}
