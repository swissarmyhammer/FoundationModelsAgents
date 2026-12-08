/// Why the `agents` tool or the `agents` endpoint does not do the work of one
/// call: a `start agent`, `send agent`, `cancel agent` or `check agent` call
/// of the tool, or a `startAgent`, `sendAgent`, `cancelAgent` or
/// `agentRun` call of the endpoint.
///
/// The checks of the work are in one place (``AgentsToolContext``), and the
/// tool and the endpoint both call them. The tool gives ``text`` as its
/// corrective. The endpoint gives the code of ``kind``.
struct AgentWorkRefusal: Error, Equatable, Sendable {
    /// The kind of the refusal: it gives the code of the endpoint.
    enum Kind: Equatable, Sendable {
        /// The input is not valid, or the work cannot occur: a blank prompt or
        /// message, an agent that is off or not permitted, the depth limit, a
        /// folder that does not exist, a run that ended, or the run of the
        /// caller itself. The endpoint gives `INVALID_AGENT`.
        case invalid

        /// No agent has the name, or no run that the caller can see has the
        /// id. The endpoint gives `NOT_FOUND`.
        case notFound

        /// The runner was stopped. The endpoint gives `RUNNER_NOT_AVAILABLE`.
        case runnerNotAvailable
    }

    /// The kind of the refusal.
    let kind: Kind

    /// The corrective text of the tool: what is wrong, and what the caller
    /// can do now.
    let text: String

    /// Makes the refusal of an input that is not valid.
    ///
    /// - Parameter text: The corrective text.
    /// - Returns: The refusal.
    static func invalid(_ text: String) -> AgentWorkRefusal {
        AgentWorkRefusal(kind: .invalid, text: text)
    }

    /// Makes the refusal of a name or an id that names nothing.
    ///
    /// - Parameter text: The corrective text.
    /// - Returns: The refusal.
    static func notFound(_ text: String) -> AgentWorkRefusal {
        AgentWorkRefusal(kind: .notFound, text: text)
    }
}

extension Result where Failure == AgentWorkRefusal {
    /// Gives the answer of the tool for the result of a work check.
    ///
    /// - Parameter text: Gives the text of the success.
    /// - Returns: The success with the text, or the corrective of the
    ///   refusal.
    func answer(_ text: (Success) -> String) -> AgentsToolAnswer {
        switch self {
        case .success(let value): .success(text(value))
        case .failure(let refusal): .corrective(refusal.text)
        }
    }
}
