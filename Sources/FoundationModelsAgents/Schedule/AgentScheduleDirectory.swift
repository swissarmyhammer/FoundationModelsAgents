import Foundation
import FoundationModelsExtras
import Synchronization
import ULID

/// The scheduled agents of each runner of one ``AgentRegistry``: the source
/// of the schedules of the `agents` endpoint (``AgentsGraph``).
///
/// The registry owns one directory. Each ``AgentRunner`` over the registry
/// registers itself here when it is made, and its scheduler puts each change
/// of a task in the one change log of the directory. The directory keeps only
/// a weak reference to each runner, and no reference to the registry. Thus
/// the host still releases a runner and the registry.
///
/// A runner leaves the directory when the host stops it or releases it. Its
/// scheduler then puts the ids of its tasks in `removed` of one change.
final class AgentScheduleDirectory: Sendable {
    /// The change log of the schedules: one event for each change of a task.
    let changeLog: ChangeLog<ChangedIDs>

    /// The feed that appends the changes of each scheduler to ``changeLog``,
    /// in the order that the schedulers made them.
    let changeFeed: AgentChangeFeed

    /// The weak reference to each registered runner, oldest first.
    private let references = Mutex<[AgentRunnerReference]>([])

    /// Makes a directory with no runner and an empty change log.
    init() {
        let changeLog = ChangeLog<ChangedIDs>(capacity: AgentRegistry.CurrentBuild.changeLogCapacity)
        self.changeLog = changeLog
        changeFeed = AgentChangeFeed(changeLog: changeLog)
    }

    /// Each registered runner that the host still holds, oldest first.
    var runners: [AgentRunner] {
        references.withLock { $0 }.compactMap(\.runner)
    }

    /// Registers a runner, and forgets each runner that was released.
    ///
    /// - Parameter reference: The weak reference to the runner, which is set.
    func register(_ reference: AgentRunnerReference) {
        references.withLock { references in
            references.removeAll { $0.runner == nil }
            references.append(reference)
        }
    }

    /// Forgets a runner that stops.
    ///
    /// - Parameter reference: The reference that ``register(_:)`` got.
    func unregister(_ reference: AgentRunnerReference) {
        references.withLock { references in
            references.removeAll { $0 === reference }
        }
    }

    /// Gives each task of each runner, oldest first.
    ///
    /// - Returns: The tasks.
    func tasks() async -> [AgentScheduledTask] {
        var tasks: [AgentScheduledTask] = []
        for runner in runners {
            tasks += await runner.scheduler.allTasks()
        }
        return tasks.sorted { $0.id < $1.id }
    }

    /// Gives each task of one session, oldest first.
    ///
    /// - Parameter session: The session.
    /// - Returns: The tasks.
    func tasks(ofSession session: ULID) async -> [AgentScheduledTask] {
        await tasks().filter { $0.owner == session }
    }

    /// Gives the task with the id `id`.
    ///
    /// - Parameter id: The id of the task.
    /// - Returns: The task, or `nil` when no runner holds it.
    func task(id: ULID) async -> AgentScheduledTask? {
        for runner in runners {
            if let task = await runner.scheduler.task(id: id) {
                return task
            }
        }
        return nil
    }
}

extension ULID {
    /// Reads an id that a model or a client wrote.
    ///
    /// - Parameter text: The text. White space at the start or the end, and
    ///   the case of the letters, do not matter.
    init?(writtenAs text: String) {
        self.init(ulidString: text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
    }
}
