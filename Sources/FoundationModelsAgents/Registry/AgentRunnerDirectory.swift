import Synchronization

/// The runners of one ``AgentRegistry``: the agent search of the `agents`
/// endpoint (``AgentsGraph``) reads the search of the first runner.
///
/// The registry owns one directory. Each ``AgentRunner`` over the registry
/// registers itself here when it is made. The directory keeps only a weak
/// reference to each runner, and no reference to the registry. Thus the host
/// still releases a runner and the registry.
///
/// A runner leaves the directory when the host stops it or releases it.
final class AgentRunnerDirectory: Sendable {
    /// A weak box of one registered runner.
    private struct WeakRunner {
        /// The runner, or `nil` after the host released it.
        weak var runner: AgentRunner?
    }

    /// The change log of the runs of each runner of the registry: the source
    /// of the subscription `runChanges(after:)` of the `agents` endpoint.
    let runChanges = RunChangeFeed()

    /// The weak box of each registered runner, oldest first.
    private let references = Mutex<[WeakRunner]>([])

    /// Each registered runner that the host still holds, oldest first.
    var runners: [AgentRunner] {
        references.withLock { $0 }.compactMap(\.runner)
    }

    /// Registers a runner, and forgets each runner that was released.
    ///
    /// - Parameter runner: The runner.
    func register(_ runner: AgentRunner) {
        references.withLock { references in
            references.removeAll { $0.runner == nil }
            references.append(WeakRunner(runner: runner))
        }
    }

    /// Forgets a runner that stops, and each runner that was released.
    ///
    /// - Parameter runner: The runner that ``register(_:)`` got.
    func unregister(_ runner: AgentRunner) {
        references.withLock { references in
            references.removeAll { $0.runner == nil || $0.runner === runner }
        }
    }
}
