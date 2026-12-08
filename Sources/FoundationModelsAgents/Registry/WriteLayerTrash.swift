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

    /// The root of the layer whose Trash holds the item.
    let layerRoot: URL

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
    ///   - root: The root of that layer.
    init(entry: TrashEntry, layer: AgentWriteLayer, root: URL) {
        id = entry.originalPath.split(separator: "/").last.map(String.init) ?? entry.originalPath
        self.layer = layer
        self.entry = entry
        layerRoot = root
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

/// A copy that a restore put back, and where it is now.
struct RestoredCopy: Sendable, Equatable {
    /// The copy that came back from the Trash.
    let copy: TrashedCopy

    /// The URL of the item folder in its layer again.
    let url: URL
}

/// Why a restore or an empty of a write layer Trash refused or failed. Each
/// writer gives it as its own error.
enum TrashRefusal: Error, Equatable {
    /// No copy in the Trash has these ids or trash ids.
    case notInTrash([String])

    /// A live item with the id is in the layer that the restore writes to.
    case restoreBlocked(id: String, layer: AgentWriteLayer)

    /// An empty gave an empty list of ids.
    case noIDs

    /// The shared store failed; the text is the reason.
    case failed(String)

    /// Runs an access of the shared store, and gives its error as a refusal.
    ///
    /// - Parameter access: The access.
    /// - Returns: The value of the access.
    /// - Throws: `notInTrash` for an entry that the store does not hold, or
    ///   `failed` with the reason.
    static func wrapping<Value>(_ access: () throws(TrashError) -> Value) throws(TrashRefusal) -> Value {
        do {
            return try access()
        } catch {
            switch error {
            case .notFound(let trashID): throw .notInTrash([trashID])
            case .exists(let path): throw .failed("Something is at '\(path)' already.")
            case .readOnlyLayer: throw .failed("The layer cannot be written.")
            case .io(let reason): throw .failed(reason)
            }
        }
    }
}

/// The error of a writer that gives each ``TrashRefusal`` as one of its own
/// cases.
protocol TrashRefusing: Error {
    /// Makes the error of a refusal.
    ///
    /// - Parameter refusal: The refusal of the Trash.
    init(_ refusal: TrashRefusal)
}

extension TrashRefusal {
    /// Runs an access of the Trash, and gives its refusal as the error of a
    /// writer.
    ///
    /// - Parameters:
    ///   - failure: The error type of the writer.
    ///   - access: The access.
    /// - Returns: The value of the access.
    /// - Throws: The error of the writer for the refusal.
    static func refusing<Value, Failure: TrashRefusing>(
        as failure: Failure.Type, _ access: () throws(TrashRefusal) -> Value
    ) throws(Failure) -> Value {
        do {
            return try access()
        } catch {
            throw Failure(error)
        }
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
    func trash(
        _ relativePaths: [String], in layer: AgentWriteLayer, at date: Date
    ) throws(TrashError) -> [TrashedCopy] {
        guard let root = root(of: layer) else {
            throw .readOnlyLayer
        }
        var copies: [TrashedCopy] = []
        for path in relativePaths {
            copies.append(TrashedCopy(entry: try store(at: root).trash(path, at: date), layer: layer, root: root))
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
            copies += try store(at: root).entries().map { TrashedCopy(entry: $0, layer: writeLayer, root: root) }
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
    private func copy(of id: String, trashID: String?, in layer: AgentWriteLayer?) throws(TrashError) -> TrashedCopy? {
        try copies(in: layer).first { copy in
            copy.id == id && (trashID.map { Trash.isSameTrashID($0, copy.trashID) } ?? true)
        }
    }

    /// Puts a copy back at its path in its layer by one rename, with no check.
    ///
    /// - Parameter copy: The copy.
    /// - Returns: The URL of the item in its layer.
    /// - Throws: `.exists` when something is at the path, and nothing
    ///   changes; another `TrashError` of the store.
    private func restore(_ copy: TrashedCopy) throws(TrashError) -> URL {
        guard let root = root(of: copy.layer) else {
            throw .readOnlyLayer
        }
        return try store(at: root).restore(copy.entry)
    }

    /// Puts a copy of an item back in its layer.
    ///
    /// Only a live item with the id in the layer of the copy refuses the
    /// restore, and nothing changes: a restore never merges two folders. An
    /// item with the id in another layer does not refuse it.
    ///
    /// - Parameters:
    ///   - id: The id of the item.
    ///   - trashID: The trash id of the copy, in any case, or `nil` for the
    ///     newest copy.
    ///   - layer: The one write layer whose Trash to read, or `nil` for each.
    ///   - liveLayers: The write layers that hold a live item with the id.
    /// - Returns: The copy and the folder in its layer.
    /// - Throws: `notInTrash` when no copy fits, `restoreBlocked` when the
    ///   layer of the copy holds the id, or `failed`.
    func restore(
        id: String, trashID: String?, in layer: AgentWriteLayer?, liveLayers: [AgentWriteLayer]
    ) throws(TrashRefusal) -> RestoredCopy {
        let found = try TrashRefusal.wrapping { () throws(TrashError) in try copy(of: id, trashID: trashID, in: layer) }
        guard let copy = found else {
            throw .notInTrash([trashID ?? id])
        }
        guard !liveLayers.contains(copy.layer) else {
            throw .restoreBlocked(id: id, layer: copy.layer)
        }
        do {
            return RestoredCopy(copy: copy, url: try restore(copy))
        } catch .exists {
            throw .restoreBlocked(id: id, layer: copy.layer)
        } catch {
            return try TrashRefusal.wrapping { () throws(TrashError) in throw error }
        }
    }

    /// Deletes copies for good, after the checks of the ids of a call.
    ///
    /// - Parameters:
    ///   - ids: The ids and the trash ids of the copies to delete, or `nil`
    ///     for each folder of the Trash.
    ///   - layer: The one write layer to empty, or `nil` for each.
    /// - Returns: The deleted copies and the ids that select no copy.
    /// - Throws: `noIDs` for an empty list, `notInTrash` when the ids select
    ///   no copy, or `failed`.
    func emptyChecked(ids: [String]?, in layer: AgentWriteLayer?) throws(TrashRefusal) -> TrashEmptyResult {
        guard ids.map({ !$0.isEmpty }) ?? true else {
            throw .noIDs
        }
        let result = try TrashRefusal.wrapping { () throws(TrashError) in try empty(ids: ids, in: layer) }
        if let ids, result.deleted.isEmpty {
            throw .notInTrash(ids)
        }
        return result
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
    private func empty(ids: [String]?, in layer: AgentWriteLayer?) throws(TrashError) -> TrashEmptyResult {
        var deleted: [TrashedCopy] = []
        var unreadable: [URL] = []
        let chosen = try ids.map { ids throws(TrashError) in
            try copies(in: layer).filter { copy in ids.contains(where: copy.isSelected(by:)) }
        }
        for (writeLayer, root) in layers where layer.map({ $0 == writeLayer }) ?? true {
            let entries = chosen.map { $0.filter { $0.layer == writeLayer }.map(\.entry) }
            guard entries.map({ !$0.isEmpty }) ?? true else { continue }
            let emptied = try store(at: root).empty(entries)
            deleted += emptied.entries.map { TrashedCopy(entry: $0, layer: writeLayer, root: root) }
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
