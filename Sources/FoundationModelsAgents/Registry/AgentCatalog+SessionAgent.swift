import FoundationModelsExtras

/// Why a session cannot start an agent.
///
/// ``AgentCatalog/sessionAgent(named:)`` throws it. It is one two-part error
/// (Extras `docs/SHARED-SURFACES.md`, "The two-part error"): a ``code``, a
/// ``message`` for a person and a ``correction`` for a model.
public struct SessionAgentRefusal: CodedError, Sendable, Equatable {
    /// The cause of a refusal.
    public enum Cause: Sendable, Equatable {
        /// No agent of the catalog has the id.
        case unknown

        /// The agent is in the catalog, but it is off.
        case off

        /// The agent is on, but a user cannot start it: its `user-invocable`
        /// key is `false`.
        case notUserInvocable
    }

    /// The id of the agent that the caller gave.
    public let id: String

    /// The cause of the refusal.
    public let cause: Cause

    /// The text for a person and the text for a model.
    let texts: TwoPartText

    /// The code of the refusal: `NOT_FOUND` for an unknown agent, and
    /// `INVALID_AGENT` for an agent that is off or not user-invocable.
    public var code: String {
        switch cause {
        case .unknown: ToolkitCode.notFound
        case .off, .notUserInvocable: AgentsAliases.agent.errorCodes.invalid
        }
    }

    /// The text for a person: the cause, in Apple's style.
    public var message: String {
        texts.message
    }

    /// The text for a model: the cause, and the ids of the agents that a
    /// session can start.
    public var correction: String? {
        texts.correction
    }
}

extension AgentCatalog {
    /// Gives the agent that a session can start with the id `id`.
    ///
    /// This is the one rule for the agent of a root session: of a session
    /// that a host opens, and of each firing of a schedule
    /// (``ScheduleSessionStarter``).
    ///
    /// - The default agent (``defaultAgentID``) is never refused. It gives
    ///   ``defaultAgent``, or `nil` when no layer gives an agent with that id
    ///   or when that agent is off. For `nil`, the host uses its built-in
    ///   default agent, as for a new session.
    /// - Another id must name an agent of this catalog that is on
    ///   (``AgentDefinition/isEnabled``) and that a user can start
    ///   (``AgentDefinition/isUserInvocable``).
    ///
    /// An agent that is off stays in the catalog: both an agent whose own
    /// file has `enabled: false`, and an agent of a farther layer that a
    /// nearer file turns off. Thus the check of ``AgentDefinition/isEnabled``
    /// is necessary.
    ///
    /// - Parameter id: The id of the agent.
    /// - Returns: The definition of the agent, or `nil` for the built-in
    ///   default agent of the host.
    /// - Throws: A ``SessionAgentRefusal`` when the agent is unknown, off, or
    ///   not user-invocable.
    public func sessionAgent(named id: String) throws(SessionAgentRefusal) -> AgentDefinition? {
        guard id != Self.defaultAgentID else {
            return defaultAgent
        }
        let available = userInvocable.map(\.id)
        guard let definition = definition(named: id) else {
            throw SessionAgentRefusal(
                id: id, cause: .unknown, texts: AgentsToolText.unknownAgent(id, available: available))
        }
        guard definition.isEnabled else {
            throw SessionAgentRefusal(id: id, cause: .off, texts: AgentsToolText.disabledAgent(id, available: available))
        }
        guard definition.isUserInvocable else {
            throw SessionAgentRefusal(
                id: id, cause: .notUserInvocable, texts: AgentsToolText.notUserInvocableAgent(id, available: available))
        }
        return definition
    }
}
