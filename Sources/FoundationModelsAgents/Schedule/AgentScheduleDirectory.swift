import Foundation
import Synchronization
import ULID

/// The runners of one ``AgentRegistry``: the agent search of the `agents`
/// endpoint (``AgentsGraph``) reads the search of the first runner.
///
/// The registry owns one directory. Each ``AgentRunner`` over the registry
/// registers itself here when it is made. The directory keeps only a weak
/// reference to each runner, and no reference to the registry. Thus the host
/// still releases a runner and the registry.
///
/// A runner leaves the directory when the host stops it or releases it.
final class AgentScheduleDirectory: Sendable {
    /// The weak reference to each registered runner, oldest first.
    private let references = Mutex<[AgentRunnerReference]>([])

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
