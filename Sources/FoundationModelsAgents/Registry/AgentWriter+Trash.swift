import Foundation
import FoundationModelsExtras
import Marketplace

// The Trash of an agent (decision of the user, 2026-12-07): `trash` moves each
// folder of an agent in one write layer to `<layer root>/.trash/agents/<ULID>/`
// with one rename, `restore` puts a copy back, and `emptyTrash` deletes copies
// for good. The shared store of Extras (`LayerTrash`, through
// `WriteLayerTrash`) does each move.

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
        return try TrashRefusal.refusing(as: AgentWriterError.self) { () throws(TrashRefusal) in
            try TrashRefusal.wrapping { () throws(TrashError) in try agentTrash.trash(paths, in: layer, at: date) }
        }
    }

    /// The live agent of an id that a trash in a layer uncovered: the copy of
    /// a lower layer that applies now. A live copy of a higher layer covered
    /// the trashed copy already, thus it is not uncovered.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - layer: The write layer of the trashed copy.
    ///   - catalog: The catalog after the trash.
    /// - Returns: The agent, or `nil` when no copy of a lower layer applies.
    func uncovered(_ id: String, below layer: AgentWriteLayer, in catalog: AgentCatalog) -> AgentDefinition? {
        guard let live = catalog.definition(named: id),
            let trashed = localLayers.lastIndex(where: { $0.source == layer.source })
        else {
            return nil
        }
        // A marketplace layer is not a local layer, and it is lower than each local layer.
        let liveIndex = localLayers.lastIndex { $0.root.standardizedFileURL == live.layer.root.standardizedFileURL }
        return liveIndex.map { $0 < trashed } ?? true ? live : nil
    }

    /// The list entry of each agent copy in the Trash of the write layers,
    /// for a list with the Trash in it.
    ///
    /// - Returns: The entries, newest first.
    /// - Throws: `writeFailed` when a Trash folder cannot be read.
    func trashEntries() throws(AgentWriterError) -> [AgentSearchEntry] {
        try trashedCopies(in: nil).map(AgentSearchEntry.init(trashed:))
    }

    /// Each agent copy in the Trash of the write layers, newest first.
    ///
    /// - Parameter layer: The one write layer to read, or `nil` for each.
    /// - Returns: The copies.
    /// - Throws: `writeFailed` when a Trash folder cannot be read.
    func trashedCopies(in layer: AgentWriteLayer?) throws(AgentWriterError) -> [TrashedCopy] {
        try TrashRefusal.refusing(as: AgentWriterError.self) { () throws(TrashRefusal) in
            try TrashRefusal.wrapping { () throws(TrashError) in try agentTrash.copies(in: layer) }
        }
    }

    /// Puts a copy of an agent back in its layer
    /// (``WriteLayerTrash/restore(id:trashID:in:liveLayers:)``).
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
        try TrashRefusal.refusing(as: AgentWriterError.self) { () throws(TrashRefusal) in
            try agentTrash.restore(id: id, trashID: trashID, in: layer, liveLayers: layers(holding: id))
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
        try TrashRefusal.refusing(as: AgentWriterError.self) { () throws(TrashRefusal) in
            try agentTrash.emptyChecked(ids: ids, in: layer)
        }
    }
}

extension AgentWriterError: TrashRefusing {
    /// Makes the error of a refusal of the Trash.
    ///
    /// - Parameter refusal: The refusal: `notInTrash`, `restoreBlocked`,
    ///   `noTrashIDs`, or `writeFailed` with the reason of the file system.
    init(_ refusal: TrashRefusal) {
        switch refusal {
        case .notInTrash(let ids): self = .notInTrash(ids: ids)
        case .restoreBlocked(let id, let layer): self = .restoreBlocked(id: id, layer: layer)
        case .noIDs: self = .noTrashIDs
        case .failed(let reason): self = .writeFailed(reason)
        }
    }
}
