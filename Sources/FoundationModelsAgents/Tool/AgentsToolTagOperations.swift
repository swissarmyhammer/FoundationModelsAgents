import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations

/// Adds tags to an agent (`tag agent`, alias `label`).
///
/// The write is the one write of the tags design of FoundationModelsExtras
/// (`docs/SHARED-SURFACES.md`, section "Tags"): an agent of the user layer or
/// the project layer gets the tags in the key `tags` of its `AGENT.md`
/// (``AgentWriter/change(id:with:tags:in:)``, the writer of `updateAgent`),
/// and an agent that only a read-only layer holds gets them in the facts file
/// of the user layer (``AgentWriter/writeFacts(id:tags:in:)``). The registry
/// then reloads. No gate stands in front of the write (D78, D87).
@Generable
@Operation(
    verb: "tag", noun: "agent",
    description: "Add tags to an agent, thus #tag in a search or a filter finds it. An agent of the user or the project layer keeps its tags in its AGENT.md, and a read-only agent keeps them in the facts file of the user layer.",
    mount: ToolMount(mode: .runToCompletion), exposure: .graphQL)
struct TagAgent {
    /// The id of the agent. The other names are `name`, and the aliases of
    /// the `id` of ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.idNamesWithNoDisplayName)
    var id: String

    /// The tags to add. The alias `tag` comes from the table of Extras.
    @Guide(description: AgentsToolGuides.tags)
    var tags: [String]
}

extension TagAgent {
    /// Adds the tags, reloads the registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The answer of ``AgentsToolWrite/changeTags(of:add:remove:in:)``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await AgentsToolWrite.changeTags(of: id, add: tags, remove: [], in: context)
    }
}

/// Removes tags from an agent (`untag agent`, alias `unlabel`).
///
/// The write is the write of ``TagAgent``. A removed tag goes from the
/// `AGENT.md` and from the facts entry of the agent. A tag that the
/// read-only file of an agent has cannot be removed, and a tag that only the
/// nested `metadata.tags` of a file has cannot be removed either: the
/// corrective tells why, and no file changes.
@Generable
@Operation(
    verb: "untag", noun: "agent",
    description: "Remove tags from an agent: from its AGENT.md and from its entry in the facts file of the user layer.",
    mount: ToolMount(mode: .runToCompletion), exposure: .graphQL)
struct UntagAgent {
    /// The id of the agent. The other names are `name`, and the aliases of
    /// the `id` of ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.idNamesWithNoDisplayName)
    var id: String

    /// The tags to remove. The alias `tag` comes from the table of Extras.
    @Guide(description: AgentsToolGuides.tags)
    var tags: [String]
}

extension UntagAgent {
    /// Removes the tags, reloads the registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The answer of ``AgentsToolWrite/changeTags(of:add:remove:in:)``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await AgentsToolWrite.changeTags(of: id, add: [], remove: tags, in: context)
    }
}

extension AgentsToolWrite {
    /// Writes a tag change of an agent, reloads the registry, and gives the
    /// answer. An agent of a writable layer gets the change in the
    /// writable layer of the highest precedence that holds it; an agent
    /// that only read-only layers hold gets it in the facts file.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - add: The tags to add.
    ///   - remove: The tags to remove.
    ///   - context: The shared context of the tool.
    /// - Returns: The file that the write changed and its layer. When no tag
    ///   changes, a sentence that says so: no file changes, and the registry
    ///   does not reload. A corrective with the `toolAnswer` of
    ///   ``AgentWriterError``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    static func changeTags(
        of id: String, add: [String], remove: [String], in context: AgentsToolContext
    ) async throws -> AgentsToolAnswer {
        let adds = !add.isEmpty
        let tags: TagEdit
        do throws(AgentWriterError) {
            tags = try AgentWriter.tagEdit(add: add, remove: remove)
        } catch {
            return .corrective(error.toolAnswer)
        }
        let write = AgentsToolWrite(
            id: id, layerName: nil, addsAgent: false, sentence: adds ? .tagged : .untagged, reportsDiagnostics: false)
        return try await write.run(
            in: context, nothingToWrite: AgentsToolWriteText.tagsUnchanged(id, adds: adds),
            readOnlyWrite: { writer, catalog throws(AgentWriterError) in
                try writer.writeFacts(id: id, tags: tags, in: catalog)
            }
        ) { writer, layer throws(AgentWriterError) in
            try writer.change(id: id, with: AgentFileFields(), tags: tags, in: layer)
        }
    }
}
