/// Why a session cannot start an agent.
///
/// ``AgentCatalog/sessionAgent(named:)`` throws it.
public struct SessionAgentRefusal: Error, Sendable, Equatable {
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

    /// The corrective as a person or a model reads it: the cause, and the
    /// ids of the agents that a session can start.
    public let reason: String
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
                id: id, cause: .unknown, reason: AgentsToolText.unknownAgent(id, available: available))
        }
        guard definition.isEnabled else {
            throw SessionAgentRefusal(id: id, cause: .off, reason: AgentsToolText.disabledAgent(id, available: available))
        }
        guard definition.isUserInvocable else {
            throw SessionAgentRefusal(
                id: id, cause: .notUserInvocable, reason: AgentsToolText.notUserInvocableAgent(id, available: available))
        }
        return definition
    }
}
