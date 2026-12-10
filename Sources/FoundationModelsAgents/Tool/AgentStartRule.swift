/// The rule of the grant of one `agents` tool: which agents the tool can
/// start.
///
/// It is a value with no reference. Thus a task that follows the reloads keeps
/// the rule, and does not keep the ``AgentsToolContext`` of the tool, its
/// runner, or the tools of its runs.
struct AgentStartRule: Sendable {
    /// The names of `Agent(a, b)`, or `nil` when the tool can start each
    /// model-visible agent.
    let allowedNames: [String]?

    /// The id of the agent of the run whose session holds the tool, or `nil`
    /// when the session is not a run.
    let ownAgentID: String?

    /// Tells whether the tool can start `definition`.
    ///
    /// - Parameter definition: An agent of the catalog.
    /// - Returns: `true` when the model can see the agent, and the grant
    ///   holds it (``permits(_:)``).
    func canStart(_ definition: AgentDefinition) -> Bool {
        definition.isModelVisible && permits(definition)
    }

    /// Tells whether the grant of the tool holds `definition`.
    ///
    /// - Parameter definition: An agent of the catalog.
    /// - Returns: `true` when the allowed names, if any, hold its id, and it
    ///   is not the agent of the run.
    func permits(_ definition: AgentDefinition) -> Bool {
        (allowedNames?.contains(definition.id) ?? true) && definition.id != ownAgentID
    }
}
