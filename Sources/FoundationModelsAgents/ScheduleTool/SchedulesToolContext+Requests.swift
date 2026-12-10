import Foundation
import FoundationModelsExtras

// The writes of the verbs of the `schedules` tool, made one time for the tool
// and for the `schedules` endpoint: each verb and its mutation run the same
// request, thus they write the same files and refuse the same values.

extension SchedulesToolContext {
    /// Gives the write of `add schedule` and of `addSchedule`.
    ///
    /// A call gives the defaults of a session: this Mac when it gives no
    /// `machine`, the user layer when it gives no `layer`, and the folder of
    /// the session as the `folder` of a schedule of the user layer. The folder
    /// of the session is the working directory of the session that makes the
    /// call (`ToolContext.current?.workingDirectory`), and else the folder
    /// that the host gave the tool (``sessionFolder``). Thus a call through
    /// `graphql` or the direct endpoint gets the folder of the model's own
    /// session too. A schedule of a project layer starts in its project
    /// folder, thus it gets no folder. A call of a model (`ToolContext.current` is set) that gives
    /// no `notify` gets the session of the model as `notify`, thus the model
    /// gets the result of each firing as mail. A call with no `ToolContext`,
    /// for example of a person, gets no `notify`. The same is true for each
    /// door: the tool, the composed namespace and the direct endpoint.
    ///
    /// - Parameters:
    ///   - id: The id of the new schedule.
    ///   - fields: The fields of the call. `machine` is the value of the call:
    ///     the word `this`, the id of a known Mac, or `nil`.
    ///   - layer: The `layer` value of the call, or `nil` for the user layer.
    /// - Returns: The write.
    /// - Throws: The corrective of a `layer` that names no write layer, or of
    ///   a `machine` that names no known Mac.
    func addRequest(
        id: String, fields: ScheduleFileFields, layer: String?
    ) throws(ScheduleInputRefusal) -> ScheduleWriteRequest {
        let target: AgentWriteLayer
        switch AgentsToolWrite.trashLayerScope(named: layer) {
        case .eachWritableLayer: target = .user
        case .layer(let named): target = named
        case .invalid(let name): throw .invalidLayer(name)
        }
        var fields = fields
        fields.move(to: try machine(given: fields.machine) ?? thisMac)
        let sessionFolder = target == .user ? (ToolContext.current?.workingDirectory ?? sessionFolder)?.path : nil
        fields.folder = fields.folder ?? sessionFolder
        fields.notify = fields.notify ?? ToolContext.current?.sessionID.description
        let now = now
        return ScheduleWriteRequest(id: id, sentence: .added, layer: target) { [fields] writer throws(ScheduleWriterError) in
            try writer.add(id: id, fields: fields, layer: target, now: now)
        }
    }

    /// Gives the write of `edit schedule` and of `updateSchedule`: the given
    /// fields, the keys to remove, and the tags to add and to remove, in the
    /// highest layer that holds the schedule.
    ///
    /// An edit never turns a schedule on by itself: only `enabled: true`
    /// does. `machine: "this"` writes the id of this Mac, thus one call moves
    /// a schedule of another Mac, or of no Mac, here. The id of a Mac of the
    /// query `machines` moves the schedule to that Mac. Each write of
    /// `machine` also writes `machineName`, the display name of the target
    /// Mac, or removes it when no source names that Mac. A removal of
    /// `machine` also removes `machineName`. A run that works on the old Mac
    /// goes on to its end there. An edit of `until`, `count` or `schedule` can
    /// make an ended schedule active again.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - fields: The fields of the call. `machine` is the value of the call.
    ///   - removing: The keys to remove, or `nil` for none.
    ///   - tags: The tag change, or `nil` for none. The tool changes tags
    ///     with `tag schedule` and `untag schedule`.
    /// - Returns: The write.
    /// - Throws: The corrective of a `machine` that names no known Mac.
    func editRequest(
        id: String, fields: ScheduleFileFields, removing: [String]?, tags: TagEdit? = nil
    ) throws(ScheduleInputRefusal) -> ScheduleWriteRequest {
        var fields = fields
        var keys = Set(removing ?? [])
        if let target = try machine(given: fields.machine) {
            fields.move(to: target)
            if target.name == nil {
                keys.insert(ScheduleFieldChanges.machineNameKey)
            }
        }
        if keys.contains(ScheduleFieldChanges.machineKey) {
            keys.insert(ScheduleFieldChanges.machineNameKey)
        }
        let now = now
        return ScheduleWriteRequest(
            id: id, sentence: .edited, unchanged: SchedulesToolText.unchanged(id, already: "has each value")
        ) { [fields] writer throws(ScheduleWriterError) in
            try writer.edit(id: id, fields: fields, removing: keys, tags: tags, now: now)
        }
    }

    /// Gives the write of `enable schedule` and of `updateSchedule` with only
    /// `enabled: true`: `enabled: true` in the file.
    ///
    /// A schedule that has ended is refused with the corrective of the
    /// writer, which says why and which edit makes it active again. The
    /// scheduler of this Mac decides the end from its record
    /// (``ScheduleRunner/end(of:)``): only the record knows a reached
    /// `count`. The writer refuses the ends that the file shows.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The write.
    /// - Throws: ``ScheduleWriterError/ended(id:end:timeZone:)`` for a
    ///   schedule that ended on this Mac.
    func enableRequest(id: String) async throws(ScheduleWriterError) -> ScheduleWriteRequest {
        if let end = await runner.end(of: id), let definition = catalog.definition(named: id) {
            throw .ended(id: id, end: end, timeZone: definition.timeZone)
        }
        let now = now
        return ScheduleWriteRequest(
            id: id, sentence: .enabled, unchanged: SchedulesToolText.unchanged(id, already: "is on")
        ) { writer throws(ScheduleWriterError) in
            try writer.enable(id: id, now: now)
        }
    }

    /// Gives the write of `disable schedule` and of `updateSchedule` with
    /// only `enabled: false`: `enabled: false` in the file.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The write.
    func disableRequest(id: String) -> ScheduleWriteRequest {
        ScheduleWriteRequest(
            id: id, sentence: .disabled, unchanged: SchedulesToolText.unchanged(id, already: "is off")
        ) { writer throws(ScheduleWriterError) in
            try writer.disable(id: id)
        }
    }

    /// Moves the folder of a schedule to the Trash of its layer by one rename
    /// (``ScheduleWriter/trash(id:layer:at:)``), reloads the registry, and
    /// makes a pass of the scheduler: the work of `trash schedule` and of
    /// `trashSchedule`. The record of the schedule on this Mac stays until an
    /// empty of the Trash.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The copies in the Trash.
    /// - Throws: The ``ScheduleWriterError`` of a refused move, or the error
    ///   of ``AgentRegistry/reload()``.
    func trash(_ id: String) async throws -> [TrashedCopy] {
        let trashed = try writer.trash(id: id, layer: nil, at: now)
        try await registry.reload()
        await runner.tick()
        return trashed
    }

    /// Puts a copy of a schedule from the Trash back in its layer
    /// (``ScheduleWriter/restore(id:trashID:layer:)``), reloads the registry,
    /// starts a new record of the schedule on this Mac
    /// (``ScheduleRunner/renewRecord(of:)``), and makes a pass of the
    /// scheduler: the work of `restore schedule` and of `restoreSchedule`.
    /// The firings of the time in the Trash do not run.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - trashID: The trash id of one copy, or `nil` for the newest copy.
    /// - Returns: The restored copy.
    /// - Throws: The ``ScheduleWriterError`` when no copy fits or a live
    ///   schedule with the id is in the layer of the copy, or the error of
    ///   ``AgentRegistry/reload()``.
    func restore(_ id: String, trashID: String?) async throws -> RestoredCopy {
        let restored = try writer.restore(id: id, trashID: trashID, layer: nil)
        try await registry.reload()
        await runner.renewRecord(of: id)
        await runner.tick()
        return restored
    }

    /// Deletes schedule copies in the Trash for good
    /// (``ScheduleWriter/emptyTrash(ids:layer:)``), and then the record on
    /// this Mac of each deleted schedule that no live schedule has
    /// (``ScheduleRunner/forgetRecords(of:)``): the work of `empty trash` and
    /// of `emptyTrash`. The catalog does not change, thus the registry does
    /// not reload.
    ///
    /// - Parameter ids: The ids and the trash ids of the copies to delete, or
    ///   `nil` for each copy.
    /// - Returns: The deleted copies.
    /// - Throws: The ``ScheduleWriterError`` of an empty list of ids or of ids
    ///   that select no copy.
    func emptyTrash(ids: [String]?) async throws(ScheduleWriterError) -> TrashEmptyResult {
        let result = try writer.emptyTrash(ids: ids, layer: nil)
        await runner.forgetRecords(of: result.deleted.map(\.id))
        return result
    }
}
