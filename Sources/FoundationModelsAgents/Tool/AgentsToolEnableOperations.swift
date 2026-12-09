import FoundationModels
import Operations

/// Turns an agent on (`enable agent`, D251).
///
/// The write goes to ``AgentWriter/change(id:with:in:)``, the writer of the
/// `updateAgent` mutation, then the registry reloads. No gate stands in front
/// of the write (D78, D87).
@Generable
@Operation(
    verb: "enable", noun: "agent",
    description: "Enable an agent in its AGENT.md, so that it can start. An AGENT.md with no frontmatter gets the fences and the enabled key, as in edit agent.",
    mount: ToolMount(mode: .runToCompletion), exposure: .graphQL)
struct EnableAgent {
    /// The id of the agent. The other names are `name`, and the aliases of
    /// the `id` of ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.idNamesWithNoDisplayName)
    var id: String
}

extension EnableAgent {
    /// Writes `enabled: true`, reloads the registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The answer of ``AgentsToolWrite/setEnabled(_:of:in:)``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await AgentsToolWrite.setEnabled(true, of: id, in: context)
    }
}

/// Turns an agent off (`disable agent`, D251). The agent stays in the catalog,
/// but it cannot start.
///
/// The write is the write of ``EnableAgent``.
@Generable
@Operation(
    verb: "disable", noun: "agent",
    description: "Disable an agent in its AGENT.md, so that it cannot start until you enable it. It stays in list agents. An AGENT.md with no frontmatter gets the fences and the enabled key, as in edit agent.",
    mount: ToolMount(mode: .runToCompletion), exposure: .graphQL)
struct DisableAgent {
    /// The id of the agent. The other names are `name`, and the aliases of
    /// the `id` of ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.idNamesWithNoDisplayName)
    var id: String
}

extension DisableAgent {
    /// Writes `enabled: false`, reloads the registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The answer of ``AgentsToolWrite/setEnabled(_:of:in:)``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await AgentsToolWrite.setEnabled(false, of: id, in: context)
    }
}

extension AgentsToolWrite {
    /// Writes the `enabled` key of an agent in the writable layer of the
    /// highest precedence that holds it, reloads the registry, and gives the
    /// answer.
    ///
    /// - Parameters:
    ///   - isEnabled: `true` to turn the agent on.
    ///   - id: The id of the agent.
    ///   - context: The shared context of the tool.
    /// - Returns: The file that the write changed and its layer, then the
    ///   diagnostics of the agent. When the agent already has the state, a
    ///   sentence that says so: no file changes, and the registry does not
    ///   reload. A corrective with the `toolAnswer` of ``AgentWriterError``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    static func setEnabled(
        _ isEnabled: Bool, of id: String, in context: AgentsToolContext
    ) async throws -> AgentsToolAnswer {
        let write = AgentsToolWrite(
            id: id, layerName: nil, addsAgent: false, sentence: isEnabled ? .enabled : .disabled,
            reportsDiagnostics: true)
        return try await write.run(
            in: context, nothingToWrite: AgentsToolWriteText.alreadySwitched(id, isEnabled: isEnabled)
        ) { writer, layer throws(AgentWriterError) in
            try writer.change(id: id, with: AgentFileFields(enabled: isEnabled), in: layer)
        }
    }
}
