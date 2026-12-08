import Foundation
import FoundationModelsExtras
import Marketplace

// The Trash of an agent (decision of the user, 2026-12-07): `trash` moves each
// folder of an agent in one write layer to `<layer root>/.trash/agents/<ULID>/`
// with one rename, `restore` puts a copy back, and `emptyTrash` deletes copies
// for good. The shared store of Extras (`LayerTrash`, through
// `WriteLayerTrash`) does each move.

/// A copy that a restore put back, and where it is now.
struct RestoredCopy: Sendable, Equatable {
    /// The copy that came back from the Trash.
    let copy: TrashedCopy

    /// The URL of the agent folder in its layer again.
    let url: URL
}

extension AgentWriter {
    /// The noun of the Trash of an agent: the folder `.trash/agents/` of a
    /// layer.
    static let trashNoun = MarketplaceLayer.agentsDirectoryName

    /// The Trash of the agents in the write layers of the writer.
    var agentTrash: WriteLayerTrash {
        WriteLayerTrash(noun: Self.trashNoun, localLayers: localLayers)
    }

    /// Moves each form of an agent in the target layer to the Trash of that
    /// layer: `<root>/<id>/` and `<root>/agents/<id>/`, each by one rename.
    /// Thus no copy of that layer stays in the catalog. A copy in a different
    /// layer stays, and a copy in a lower layer then applies.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - layer: The target layer.
    ///   - date: The time of the trash.
    /// - Returns: The copies in the Trash, one for each form.
    /// - Throws: `invalidID`, `reservedID`, `cannotRemoveDefault`,
    ///   `layerUnavailable`, `notFound`, or `writeFailed` when the file system
    ///   refuses the move.
    func trash(id: String, layer: AgentWriteLayer, at date: Date) throws(AgentWriterError) -> [TrashedCopy] {
        let paths = try removableFolders(of: id, in: layer).paths
        return try Self.trashAccess { () throws(TrashError) in try agentTrash.trash(paths, in: layer, at: date) }
    }

    /// Each agent copy in the Trash of the write layers, newest first.
    ///
    /// - Parameter layer: The one write layer to read, or `nil` for each.
    /// - Returns: The copies.
    /// - Throws: `writeFailed` when a Trash folder cannot be read.
    func trashedCopies(in layer: AgentWriteLayer?) throws(AgentWriterError) -> [TrashedCopy] {
        try Self.trashAccess { () throws(TrashError) in try agentTrash.copies(in: layer) }
    }

    /// Puts a copy of an agent back in its layer.
    ///
    /// Only a live agent with the id in the layer of the copy refuses the
    /// restore, and nothing changes: a restore never merges two folders. An
    /// agent with the id in another layer does not refuse it.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - trashID: The trash id of the copy, in any case, or `nil` for the
    ///     newest copy.
    ///   - layer: The one write layer whose Trash to read, or `nil` for each.
    /// - Returns: The copy and the folder in its layer.
    /// - Throws: `notInTrash` when no copy fits, `restoreBlocked` when the
    ///   layer of the copy holds the id, or `writeFailed`.
    func restore(id: String, trashID: String?, layer: AgentWriteLayer?) throws(AgentWriterError) -> RestoredCopy {
        let trash = agentTrash
        guard let copy = try Self.trashAccess({ () throws(TrashError) in try trash.copy(of: id, trashID: trashID, in: layer) })
        else {
            throw .notInTrash(ids: [trashID ?? id])
        }
        guard !layers(holding: id).contains(copy.layer) else {
            throw .restoreBlocked(id: id, layer: copy.layer)
        }
        do {
            return RestoredCopy(copy: copy, url: try trash.restore(copy))
        } catch .exists {
            throw .restoreBlocked(id: id, layer: copy.layer)
        } catch {
            throw Self.trashFailure(error)
        }
    }

    /// Deletes agent copies in the Trash for good. It is the only write that
    /// deletes an agent.
    ///
    /// - Parameters:
    ///   - ids: The ids and the trash ids of the copies to delete, or `nil`
    ///     for each copy, also a folder of the Trash that is not a readable
    ///     entry. An id of an agent selects each copy of it, and a trash id
    ///     one copy.
    ///   - layer: The one write layer to empty, or `nil` for each.
    /// - Returns: The deleted copies and the ids that select no copy.
    /// - Throws: `noTrashIDs` for an empty list, `notInTrash` when the ids
    ///   select no copy, or `writeFailed`.
    func emptyTrash(ids: [String]?, layer: AgentWriteLayer?) throws(AgentWriterError) -> TrashEmptyResult {
        guard ids.map({ !$0.isEmpty }) ?? true else {
            throw .noTrashIDs
        }
        let result = try Self.trashAccess { () throws(TrashError) in try agentTrash.empty(ids: ids, in: layer) }
        if let ids, result.deleted.isEmpty {
            throw .notInTrash(ids: ids)
        }
        return result
    }

    /// Runs an access of the shared store, and gives its error as the error of
    /// the writer.
    ///
    /// - Parameter access: The access.
    /// - Returns: The value of the access.
    /// - Throws: The error of ``trashFailure(_:)``.
    static func trashAccess<Value>(_ access: () throws(TrashError) -> Value) throws(AgentWriterError) -> Value {
        do {
            return try access()
        } catch {
            throw trashFailure(error)
        }
    }

    /// The error of the writer for an error of the shared store.
    ///
    /// - Parameter error: The error of the store.
    /// - Returns: `notInTrash` for an entry that the store does not hold, or
    ///   `writeFailed` with the reason.
    static func trashFailure(_ error: TrashError) -> AgentWriterError {
        switch error {
        case .notFound(let trashID): .notInTrash(ids: [trashID])
        case .exists(let path): .writeFailed("Something is at '\(path)' already.")
        case .readOnlyLayer: .writeFailed("The layer cannot be written.")
        case .io(let reason): .writeFailed(reason)
        }
    }
}
