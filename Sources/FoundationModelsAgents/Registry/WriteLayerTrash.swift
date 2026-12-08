import Foundation
import FoundationModelsExtras

// The Trash of a file noun of this package, an agent or a schedule, in the
// write layers (decision of the user, 2026-12-07; Extras
// docs/SHARED-SURFACES.md, "Form 1: a file noun"). The shared store of Extras
// (`LayerTrash`) moves an item folder into `<layer root>/.trash/<noun>/<ULID>/`
// with one rename, reads the entries, puts an entry back, and deletes entries
// for good. This file keeps only the mapping of the package: which write layer
// holds an entry, the id of the item of an entry, and which entries an id or a
// trash id selects.

/// One item in the Trash of a write layer: an agent or a schedule.
struct TrashedCopy: Sendable, Hashable {
    /// The id of the item: the last component of its path before the trash.
    let id: String

    /// The write layer whose Trash holds the item. A restore puts it back in
    /// this layer.
    let layer: AgentWriteLayer

    /// The entry of the shared store.
    let entry: TrashEntry

    /// The trash id: the ULID text of the folder of this trash.
    var trashID: String {
        entry.trashID
    }

    /// The time of the trash.
    var trashedAt: Date {
        entry.trashedAt
    }

    /// The renamed item folder in the Trash.
    var url: URL {
        entry.url
    }

    /// Makes the copy of an entry.
    ///
    /// - Parameters:
    ///   - entry: The entry of the shared store.
    ///   - layer: The write layer whose Trash holds it.
    init(entry: TrashEntry, layer: AgentWriteLayer) {
        id = entry.originalPath.split(separator: "/").last.map(String.init) ?? entry.originalPath
        self.layer = layer
        self.entry = entry
    }

    /// Tells if an id of `empty trash` selects this copy: the id of the item
    /// selects each copy of it, and a trash id, in any case, selects one copy.
    ///
    /// - Parameter id: The id or the trash id of the call.
    /// - Returns: `true` when the id selects the copy.
    func isSelected(by id: String) -> Bool {
        id == self.id || Trash.isSameTrashID(id, trashID)
    }
}

/// What one `empty trash` of a write layer Trash deleted for good.
struct TrashEmptyResult: Sendable, Equatable {
    /// The deleted copies, newest first.
    let deleted: [TrashedCopy]

    /// The folders of the Trash that held no readable entry and that the
    /// empty deleted too.
    let unreadable: [URL]

    /// The ids of the call that select no copy.
    let missingIDs: [String]

    /// The count of the deleted folders: the copies and the unreadable
    /// folders.
    var count: Int {
        deleted.count + unreadable.count
    }
}

/// The Trash of one noun in each write layer of a stack.
struct WriteLayerTrash: Sendable {
    /// The noun of the Trash: the name of its folder under `.trash`.
    let noun: String

    /// The target layer of each write layer that the stack has, in the order
    /// of ``AgentWriteLayer/allCases``.
    let layers: [(layer: AgentWriteLayer, root: URL)]

    /// Makes the Trash of a noun over the local layers of a stack.
    ///
    /// - Parameters:
    ///   - noun: The noun of the Trash, for example `agents`.
    ///   - localLayers: The local layers, lowest precedence first. The target
    ///     layer of a write layer is the highest local layer of its source.
    init(noun: String, localLayers: [DotfolderStack.Layer]) {
        self.noun = noun
        layers = AgentWriteLayer.allCases.compactMap { layer in
            localLayers.last { $0.source == layer.source }.map { (layer, $0.root) }
        }
    }

    /// Moves items of one write layer into its Trash, each by one rename.
    ///
    /// - Parameters:
    ///   - relativePaths: The paths of the item folders, relative to the
    ///     layer root.
    ///   - layer: The write layer.
    ///   - date: The time of the trash.
    /// - Returns: The copies in the Trash, in the order of the paths.
    /// - Throws: The `TrashError` of the store. An item that moved before the
    ///   error stays in the Trash.
    func trash(_ relativePaths: [String], in layer: AgentWriteLayer, at date: Date) throws(TrashError) -> [TrashedCopy] {
        guard let root = root(of: layer) else {
            throw .readOnlyLayer
        }
        var copies: [TrashedCopy] = []
        for path in relativePaths {
            copies.append(TrashedCopy(entry: try store(at: root).trash(path, at: date), layer: layer))
        }
        return copies
    }

    /// Each copy in the Trash, newest first: the one order of the Trash, the
    /// trash id descending (`Trash.isNewer(_:than:)`).
    ///
    /// - Parameter layer: The one write layer to read, or `nil` for each.
    /// - Returns: The copies.
    /// - Throws: The `TrashError` of a read.
    func copies(in layer: AgentWriteLayer? = nil) throws(TrashError) -> [TrashedCopy] {
        var copies: [TrashedCopy] = []
        for (writeLayer, root) in layers where layer.map({ $0 == writeLayer }) ?? true {
            copies += try store(at: root).entries().map { TrashedCopy(entry: $0, layer: writeLayer) }
        }
        return copies.sorted { Trash.isNewer($0.trashID, than: $1.trashID) }
    }

    /// The copy of an item that a restore puts back.
    ///
    /// - Parameters:
    ///   - id: The id of the item.
    ///   - trashID: The trash id of the copy, in any case, or `nil` for the
    ///     newest copy.
    ///   - layer: The one write layer to read, or `nil` for each.
    /// - Returns: The copy, or `nil` when no copy fits.
    /// - Throws: The `TrashError` of a read.
    func copy(of id: String, trashID: String?, in layer: AgentWriteLayer?) throws(TrashError) -> TrashedCopy? {
        try copies(in: layer).first { copy in
            copy.id == id && (trashID.map { Trash.isSameTrashID($0, copy.trashID) } ?? true)
        }
    }

    /// Puts a copy back at its path in its layer by one rename.
    ///
    /// - Parameter copy: The copy.
    /// - Returns: The URL of the item in its layer.
    /// - Throws: `.exists` when something is at the path, and nothing
    ///   changes; another `TrashError` of the store.
    func restore(_ copy: TrashedCopy) throws(TrashError) -> URL {
        guard let root = root(of: copy.layer) else {
            throw .readOnlyLayer
        }
        return try store(at: root).restore(copy.entry)
    }

    /// Deletes copies for good.
    ///
    /// - Parameters:
    ///   - ids: The ids and the trash ids of the copies to delete, or `nil`
    ///     for each folder of the Trash, also one that is not a readable
    ///     entry.
    ///   - layer: The one write layer to empty, or `nil` for each.
    /// - Returns: The deleted copies, and the ids that select no copy.
    /// - Throws: The `TrashError` of a read or a delete.
    func empty(ids: [String]?, in layer: AgentWriteLayer?) throws(TrashError) -> TrashEmptyResult {
        var deleted: [TrashedCopy] = []
        var unreadable: [URL] = []
        let chosen = try ids.map { ids throws(TrashError) in
            try copies(in: layer).filter { copy in ids.contains(where: copy.isSelected(by:)) }
        }
        for (writeLayer, root) in layers where layer.map({ $0 == writeLayer }) ?? true {
            let entries = chosen.map { $0.filter { $0.layer == writeLayer }.map(\.entry) }
            guard entries.map({ !$0.isEmpty }) ?? true else { continue }
            let emptied = try store(at: root).empty(entries)
            deleted += emptied.entries.map { TrashedCopy(entry: $0, layer: writeLayer) }
            unreadable += emptied.unreadable
        }
        let missing = ids?.filter { id in !(chosen ?? []).contains { $0.isSelected(by: id) } } ?? []
        return TrashEmptyResult(
            deleted: deleted.sorted { Trash.isNewer($0.trashID, than: $1.trashID) }, unreadable: unreadable,
            missingIDs: missing)
    }

    /// The root of the target layer of a write layer.
    ///
    /// - Parameter layer: The write layer.
    /// - Returns: The root, or `nil` when the stack has no such layer.
    private func root(of layer: AgentWriteLayer) -> URL? {
        layers.first { $0.layer == layer }?.root
    }

    /// The shared store of the Trash of the noun in one layer.
    ///
    /// - Parameter root: The root of the layer.
    /// - Returns: The store.
    private func store(at root: URL) -> LayerTrash {
        LayerTrash(root: root, noun: noun)
    }
}
