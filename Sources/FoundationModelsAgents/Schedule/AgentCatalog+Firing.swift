/// Why the agent of a firing cannot start: the corrective of the `agents`
/// tool for that agent.
struct AgentFiringRefusal: Error, Equatable {
    /// The corrective as a person reads it: the agent is unknown or off,
    /// with the names of the agents that can start.
    let reason: String
}

extension AgentCatalog {
    /// Gives the agent of a firing of a schedule.
    ///
    /// This is the one lookup of the agent of a firing, for the scheduler of
    /// a session and for the scheduler of the process. The caller reads the
    /// current catalog at each firing, thus a reload changes the next firing.
    /// The default agent can fire, though the `agents` tool never starts it.
    ///
    /// - Parameter name: The id of the agent.
    /// - Returns: The definition of the agent.
    /// - Throws: An ``AgentFiringRefusal`` with the corrective of the `agents`
    ///   tool when no agent has the id, or when the agent is off.
    func firingDefinition(named name: String) throws(AgentFiringRefusal) -> AgentDefinition {
        let available = modelVisible.map(\.id)
        guard let definition = definition(named: name) else {
            throw AgentFiringRefusal(reason: AgentsToolText.unknownAgent(name, available: available))
        }
        guard definition.isEnabled else {
            throw AgentFiringRefusal(reason: AgentsToolText.disabledAgent(name, available: available))
        }
        return definition
    }
}
