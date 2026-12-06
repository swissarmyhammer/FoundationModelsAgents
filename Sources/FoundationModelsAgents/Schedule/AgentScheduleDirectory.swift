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
        await holder(ofTask: id)?.task
    }

    /// Gives the task with the id `id`, and the runner that holds it.
    ///
    /// - Parameter id: The id of the task.
    /// - Returns: The task and its runner, or `nil` when no runner holds it.
    func holder(ofTask id: ULID) async -> (runner: AgentRunner, task: AgentScheduledTask)? {
        for runner in runners {
            if let task = await runner.scheduler.task(id: id) {
                return (runner, task)
            }
        }
        return nil
    }

    /// Gives the runner that schedules an agent for a session.
    ///
    /// A runner does not know the root session of its host before that
    /// session starts a run or a schedule. Thus the only runner of the
    /// registry takes each session.
    ///
    /// - Parameter session: The session.
    /// - Returns: The runner with the open run `session`, or else the runner
    ///   that has a task or a work site of the session, or else the only
    ///   runner. `nil` when no runner is left, or when no one of several
    ///   runners knows the session.
    func runner(ofSession session: ULID) async -> AgentRunner? {
        let runners = runners
        for runner in runners {
            if await runner.openRuns[session] != nil {
                return runner
            }
        }
        for runner in runners {
            if await runner.scheduler.knows(session: session) {
                return runner
            }
        }
        return runners.count == 1 ? runners.first : nil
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
