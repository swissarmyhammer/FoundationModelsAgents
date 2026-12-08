import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations

// The operations of the Trash of the `agents` tool (decision of the user,
// 2026-12-07; Extras docs/SHARED-SURFACES.md): `trash agent` with the aliases
// `remove`, `delete`, `rm` and `del`, `restore agent` with the aliases
// `untrash` and `putBack`, and `empty trash`. The table of the noun
// (`NounAliasTable.makeCatalog(singular:plural:trash:)`) gives each alias.
// Each write goes to `AgentWriter`, the writer of the `trashAgent`,
// `restoreAgent` and `emptyTrash` mutations.

/// Moves an agent to the Trash of its layer (`trash agent`).
///
/// Each form of the agent folder in the layer moves by one rename, with each
/// of its files. A copy of the agent in another layer stays, and a copy in a
/// lower layer then applies: the answer names it. The registry then reloads.
/// The operation deletes nothing, thus its fact is `change`.
@Generable
@Operation(
    verb: "trash", noun: "agent",
    description: "Move an agent folder, with all its files, to the Trash of its layer. restore agent puts it back, and only empty trash deletes it.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct TrashAgent {
    /// The id of the agent. The other names are `name`, and the aliases of
    /// the `id` of ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.idNamesWithNoDisplayName)
    var id: String

    /// The layer to move the agent from, or `nil` for the writable layer of
    /// the highest precedence that holds it.
    @Guide(description: AgentsToolGuides.layer)
    var layer: String?
}

extension TrashAgent {
    /// Moves the agent folders of the layer to its Trash, reloads the
    /// registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: Each folder in the Trash and its layer, the trash ids, the
    ///   copy of a lower layer that applies now, and how to restore it. A
    ///   corrective for a bad layer, a read-only agent
    ///   (`Trash.readOnlyCorrective(id:noun:)`), or with the message of
    ///   ``AgentWriterError``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        var trashed: [TrashedCopy] = []
        var trashedLayer = AgentWriteLayer.user
        let write = AgentsToolWrite(
            id: id, layerName: layer, addsAgent: false, sentence: .trashed, reportsDiagnostics: false,
            refusal: AgentsToolWriteText.trashRefusal(of:))
        let answer = try await write.run(in: context) { writer, layer throws(AgentWriterError) in
            trashed = try writer.trash(id: id, layer: layer, at: Date())
            trashedLayer = layer
            return trashed.map(\.url)
        }
        guard case .success(let text) = answer else {
            return answer
        }
        let writer = AgentWriter(registry: context.runner.registry)
        let uncovered = writer.uncovered(id, below: trashedLayer, in: context.runner.registry.catalog()).map {
            AgentsToolWriteText.uncovered(id: id, layer: $0.layer.source)
        }
        return .success(
            AgentsToolWriteText.joined(
                [text, AgentsToolWriteText.trashIDs(of: trashed)] + [uncovered].compactMap(\.self)
                    + [AgentsToolWriteText.trashNext]))
    }
}

/// Puts an agent from the Trash back in its layer (`restore agent`).
///
/// A bare id restores the newest copy in the Trash of any writable layer;
/// `trashID` selects one copy, and `layer` one layer. Only a live agent with
/// the id in the layer of the copy refuses the restore. The operation
/// deletes nothing, thus its fact is `change`.
@Generable
@Operation(
    verb: "restore", noun: "agent",
    description: "Put an agent from the Trash back in its layer. A live agent with the same id in that layer refuses the restore.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct RestoreAgent {
    /// The id of the agent. The other names are `name`, and the aliases of
    /// the `id` of ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: AgentsAliases.idNamesWithNoDisplayName)
    var id: String

    /// The trash id of one copy, or `nil` for the newest copy.
    @Guide(description: AgentsToolGuides.trashID)
    var trashID: String?

    /// The layer whose Trash to read, or `nil` for each writable layer.
    @Guide(description: AgentsToolGuides.layer)
    var layer: String?
}

extension RestoreAgent {
    /// Puts the copy back, reloads the registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The folder in its layer, then the diagnostics of the new
    ///   catalog for the id. A corrective for a bad layer, or with the
    ///   message of ``AgentWriterError``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        guard let named = AgentsToolWrite.trashLayer(named: layer) else {
            return .corrective(AgentsToolWriteText.invalidLayer(layer ?? ""))
        }
        let registry = context.runner.registry
        let restored: RestoredCopy
        do {
            restored = try AgentWriter(registry: registry).restore(id: id, trashID: trashID, layer: named)
        } catch {
            return .corrective(AgentsToolWriteText.refusal(of: error))
        }
        try await registry.reload()
        return .success(
            AgentsToolWriteText.joined([
                AgentsToolWriteText.Sentence.restored.text(id: id, layer: restored.copy.layer, changed: [restored.url]),
                AgentsToolWriteText.catalogReport(of: id, in: registry.catalog())
            ]))
    }
}

/// Deletes agents in the Trash for good (`empty trash`). It is the only
/// operation that deletes an agent, thus its fact is `delete`. A call with no
/// `op` never runs it: each parameter is optional, thus an empty payload fits
/// it.
@Generable
@Operation(
    verb: "empty", noun: "trash",
    description: "Delete agents in the Trash for good, with no way to restore them. Give ids to delete some of them, or leave them out to delete each one.",
    mount: ToolMount(mode: .runToCompletion), isInferable: false, facts: [.delete])
struct EmptyTrash {
    /// The ids and the trash ids of the copies to delete, or `nil` for each
    /// copy. `id` is an alias in the table of the noun.
    @Guide(description: AgentsToolGuides.ids)
    @OperationParam(aliases: AgentsAliases.emptyTrashIDNames)
    var ids: [String]?

    /// The layer whose Trash to empty, or `nil` for each writable layer.
    @Guide(description: AgentsToolGuides.layer)
    @OperationParam(aliases: AgentsAliases.layerNames)
    var layer: String?
}

extension EmptyTrash {
    /// Deletes the copies, and reports the result. The catalog does not
    /// change, thus the registry does not reload.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The count and each deleted copy, and each id that selects
    ///   no copy. A corrective for a bad layer, or with the message of
    ///   ``AgentWriterError``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        guard let named = AgentsToolWrite.trashLayer(named: layer) else {
            return .corrective(AgentsToolWriteText.invalidLayer(layer ?? ""))
        }
        do {
            let result = try AgentWriter(registry: context.runner.registry).emptyTrash(ids: ids, layer: named)
            return .success(AgentsToolWriteText.emptied(result))
        } catch {
            return .corrective(AgentsToolWriteText.refusal(of: error))
        }
    }
}
