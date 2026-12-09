import FoundationModelsExtras

/// Why the `agents` tool or the `agents` endpoint does not do the work of one
/// call: a `start agent`, `send agent`, `send caller`, `cancel agent` or
/// `check agent` call of the tool, or a `startAgent`, `sendAgent`, `cancelAgent` or
/// `agentRun` call of the endpoint.
///
/// The checks of the work are in one place (``AgentsToolContext``), and the
/// tool and the endpoint both call them. The refusal is one two-part error
/// (Extras `docs/SHARED-SURFACES.md`, "The two-part error"): the tool answers
/// its `toolAnswer`, and the endpoint gives the code of ``kind``.
struct AgentWorkRefusal: CodedError, Equatable, Sendable {
    /// The kind of the refusal: it gives the code of the endpoint.
    enum Kind: Equatable, Sendable {
        /// The input is not valid, or the work cannot occur: a blank prompt or
        /// message, an agent that is off or not permitted, the depth limit, a
        /// folder that does not exist, a run that ended, the run of the
        /// caller itself, a session with no caller, or a caller that cannot
        /// get mail now. The endpoint gives `INVALID_AGENT`.
        case invalid

        /// No agent has the name, or no run that the caller can see has the
        /// id, for example the completion token of a pending call of another
        /// tool. The endpoint gives `NOT_FOUND`.
        case notFound

        /// The runner was stopped. The endpoint gives `RUNNER_NOT_AVAILABLE`.
        case runnerNotAvailable
    }

    /// The kind of the refusal.
    let kind: Kind

    /// The text for a person and the text for a model.
    let texts: TwoPartText

    /// The code of the kind: `INVALID_AGENT`, `NOT_FOUND` or
    /// `RUNNER_NOT_AVAILABLE`.
    var code: String {
        switch kind {
        case .invalid: AgentsAliases.agent.errorCodes.invalid
        case .notFound: ToolkitCode.notFound
        case .runnerNotAvailable: AgentsGraphError.runnerNotAvailable.code
        }
    }

    /// The text for a person: what is wrong.
    var message: String {
        texts.message
    }

    /// The text for a model: what is wrong, and what the caller can do now.
    var correction: String? {
        texts.correction
    }

    /// Makes the refusal of an input that is not valid.
    ///
    /// - Parameter texts: The two texts.
    /// - Returns: The refusal.
    static func invalid(_ texts: TwoPartText) -> AgentWorkRefusal {
        AgentWorkRefusal(kind: .invalid, texts: texts)
    }

    /// Makes the refusal of a name or an id that names nothing.
    ///
    /// - Parameter texts: The two texts.
    /// - Returns: The refusal.
    static func notFound(_ texts: TwoPartText) -> AgentWorkRefusal {
        AgentWorkRefusal(kind: .notFound, texts: texts)
    }
}

extension Result where Failure == AgentWorkRefusal {
    /// Gives the answer of the tool for the result of a work check.
    ///
    /// - Parameter text: Gives the text of the success.
    /// - Returns: The success with the text, or the `toolAnswer` of the
    ///   refusal as a corrective.
    func answer(_ text: (Success) -> String) -> AgentsToolAnswer {
        switch self {
        case .success(let value): .success(text(value))
        case .failure(let refusal): .corrective(refusal.toolAnswer)
        }
    }
}
