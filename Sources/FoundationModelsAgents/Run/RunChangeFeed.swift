import FoundationModelsExtras
import Synchronization
import ULID

/// One change of one run in the feed of the runs (``RunChangeFeed``): its id
/// as an added or a changed id, and the session that started the run, for the
/// visibility of the change.
struct RunChange: Sendable {
    /// The id of the run: added when the run starts, changed when its status
    /// changes and when it ends.
    let ids: ChangedIDs

    /// The session that started the run, or `nil` for a run that the host
    /// started. A model sees only the changes of the runs of its own session.
    let caller: ULID?
}

/// The change log of the runs of one ``AgentRegistry``: the source of the
/// subscription `runChanges(after:)` of the `agents` endpoint, in the shared
/// form of the changes (`IDChange`, a cursor, and `RESYNC_REQUIRED`).
///
/// Each runner of the registry records here each start of a run, each change
/// of its status, and its end (``RunChangeHub/publish(_:isStart:)``). A record comes
/// under the lock of the hub of its runner, and the feed appends the records
/// to the log in the order that they came, with one task. The task starts at
/// the first record, and it ends when the feed is released: a registry with no
/// run starts no task.
final class RunChangeFeed: Sendable {
    /// The log of the changes. Its capacity is the capacity of the change log
    /// of the catalog (``AgentRegistry/CurrentBuild/changeLogCapacity``).
    let changeLog = ChangeLog<RunChange>(capacity: AgentRegistry.CurrentBuild.changeLogCapacity)

    /// One item of the stream of the pump: a change to append, or a wait that
    /// the pump ends when it reaches it (``flushed()``).
    private enum Item: Sendable {
        /// A change to append.
        case change(RunChange)

        /// A wait for each change before it.
        case flush(CheckedContinuation<Void, Never>)
    }

    /// The stream that keeps the order of the records, and the task that
    /// appends each record to the log.
    private struct Pump {
        /// The end of the stream that ``record(_:)`` yields into.
        let continuation: AsyncStream<Item>.Continuation

        /// The task that appends each record to the log.
        let task: Task<Void, Never>
    }

    /// The pump, or `nil` before the first record.
    private let pump = Mutex<Pump?>(nil)

    /// Records one change of a run. The call does not wait for the append.
    ///
    /// - Parameter change: The change.
    func record(_ change: RunChange) {
        pump.withLock { pump in
            if pump == nil {
                let (stream, continuation) = AsyncStream<Item>.makeStream()
                let log = changeLog
                let task = Task {
                    for await item in stream {
                        switch item {
                        case .change(let change): _ = await log.append(change)
                        case .flush(let wait): wait.resume()
                        }
                    }
                }
                pump = Pump(continuation: continuation, task: task)
            }
            pump?.continuation.yield(.change(change))
        }
    }

    /// Waits until each change that ``record(_:)`` got before the call is in
    /// the log. It returns at once when no change came.
    func flushed() async {
        await withCheckedContinuation { (wait: CheckedContinuation<Void, Never>) in
            let isQueued = pump.withLock { pump -> Bool in
                guard let pump, case .enqueued = pump.continuation.yield(.flush(wait)) else { return false }
                return true
            }
            if !isQueued {
                wait.resume()
            }
        }
    }

    /// Ends the stream, thus the task of the pump ends after its last append.
    deinit {
        pump.withLock { $0?.continuation.finish() }
    }
}
