@testable import FoundationModelsAgents
import FoundationModelsExtras

/// The answer of the `agents` tool for a call that names two different
/// agents (``AgentsToolText/conflictingAgentNames(_:_:field:)``).
enum ConflictingNamesAnswer {
    /// Gives the answer of a call that names two agents.
    ///
    /// - Parameters:
    ///   - first: The first agent that the call names.
    ///   - second: The second agent that the call names.
    ///   - field: The field to give the agent in. The default is `name`.
    /// - Returns: The `toolAnswer` of the refusal.
    static func of(_ first: String, _ second: String, field: String = AgentsAliases.nameParameter) -> String {
        AgentsToolRefusal.invalid(AgentsToolText.conflictingAgentNames(first, second, field: field)).toolAnswer
    }
}
