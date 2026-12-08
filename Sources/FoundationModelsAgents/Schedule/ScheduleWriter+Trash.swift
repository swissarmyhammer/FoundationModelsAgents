import Foundation
import FoundationModelsExtras

// The Trash of a schedule (decision of the user, 2026-12-07): `trash` moves
// the folder `<layer root>/schedules/<id>/` to
// `<layer root>/.trash/schedules/<ULID>/` with one rename, `restore` puts a copy
// back, and `emptyTrash` deletes copies for good. The shared store of Extras
// (`LayerTrash`, through `WriteLayerTrash`) does each move.
//
// The writer changes only files. The state record of a schedule on this Mac
// (`ScheduleRecord`) stays while the file is in the Trash; after an empty of
// the Trash the caller deletes it (`ScheduleRunner.forgetRecords(of:)`), and
// after a restore the caller starts a new one (`ScheduleRunner.renewRecord(of:)`).

extension ScheduleWriter {
    /// The noun of the Trash of a schedule: the folder `.trash/schedules/` of a
    /// layer.
    static let trashNoun = ScheduleLayerScan.directoryName

    /// The Trash of the schedules in the write layers of the writer.
    var scheduleTrash: WriteLayerTrash {
        WriteLayerTrash(noun: Self.trashNoun, localLayers: localLayers)
    }

    /// Moves the folder of a schedule to the Trash of its layer by one rename.
    /// A copy in a different layer stays, and a copy in a lower layer then
    /// applies.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    ///   - date: The time of the trash.
    /// - Returns: The copy in the Trash.
    /// - Throws: `invalidID`, `layerUnavailable`, `notFound`, or
    ///   `writeFailed` when the file system refuses the move.
    func trash(id: String, layer: AgentWriteLayer?, at date: Date) throws(ScheduleWriterError) -> [TrashedCopy] {
        let target = try located(id, in: layer)
        guard let writeLayer = AgentWriteLayer.allCases.first(where: { $0.source == target.source }) else {
            throw .notFound(id: id, layer: layer, existsIn: layers(holding: id))
        }
        let path = "\(ScheduleLayerScan.directoryName)/\(id)"
        return try TrashRefusal.refusing(as: ScheduleWriterError.self) { () throws(TrashRefusal) in
            try TrashRefusal.wrapping { () throws(TrashError) in
                try scheduleTrash.trash([path], in: writeLayer, at: date)
            }
        }
    }

    /// Each schedule copy in the Trash of the write layers, newest first.
    ///
    /// - Parameter layer: The one write layer to read, or `nil` for each.
    /// - Returns: The copies.
    /// - Throws: `writeFailed` when a Trash folder cannot be read.
    func trashedCopies(in layer: AgentWriteLayer?) throws(ScheduleWriterError) -> [TrashedCopy] {
        try TrashRefusal.refusing(as: ScheduleWriterError.self) { () throws(TrashRefusal) in
            try TrashRefusal.wrapping { () throws(TrashError) in try scheduleTrash.copies(in: layer) }
        }
    }

    /// Puts a copy of a schedule back in its layer
    /// (``WriteLayerTrash/restore(id:trashID:in:liveLayers:)``). Only the file
    /// comes back: the caller starts a new state record.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - trashID: The trash id of the copy, in any case, or `nil` for the
    ///     newest copy.
    ///   - layer: The one write layer whose Trash to read, or `nil` for each.
    /// - Returns: The copy and the folder in its layer.
    /// - Throws: `notInTrash` when no copy fits, `restoreBlocked` when the
    ///   layer of the copy holds the id, or `writeFailed`.
    func restore(id: String, trashID: String?, layer: AgentWriteLayer?) throws(ScheduleWriterError) -> RestoredCopy {
        try TrashRefusal.refusing(as: ScheduleWriterError.self) { () throws(TrashRefusal) in
            try scheduleTrash.restore(id: id, trashID: trashID, in: layer, liveLayers: layers(holding: id))
        }
    }

    /// Deletes schedule copies in the Trash for good. It is the only write
    /// that deletes a schedule file; the caller then deletes the state record
    /// of each id that no live schedule has.
    ///
    /// - Parameters:
    ///   - ids: The ids and the trash ids of the copies to delete, or `nil`
    ///     for each copy, also a folder of the Trash that is not a readable
    ///     entry.
    ///   - layer: The one write layer to empty, or `nil` for each.
    /// - Returns: The deleted copies and the ids that select no copy.
    /// - Throws: `noTrashIDs` for an empty list, `notInTrash` when the ids
    ///   select no copy, or `writeFailed`.
    func emptyTrash(ids: [String]?, layer: AgentWriteLayer?) throws(ScheduleWriterError) -> TrashEmptyResult {
        try TrashRefusal.refusing(as: ScheduleWriterError.self) { () throws(TrashRefusal) in
            try scheduleTrash.emptyChecked(ids: ids, in: layer)
        }
    }
}

extension ScheduleWriterError: TrashRefusing {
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
