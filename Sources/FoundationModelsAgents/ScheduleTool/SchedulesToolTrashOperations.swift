import FoundationModels
import FoundationModelsExtras
import Operations

/// Moves a schedule to the Trash of its layer (`trash schedule`, aliases
/// `remove`, `delete`, `rm`, `del` and `cancel`).
@Generable
@Operation(
    verb: "trash", noun: "schedule",
    description: "Move a schedule folder to the Trash of its layer: it does not fire. restore schedule puts it back, and only empty trash deletes it.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesTrash {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String
}

extension SchedulesTrash {
    /// Moves the folder of the schedule to the Trash of its layer by one
    /// rename (``ScheduleWriter/trash(id:layer:at:)``), reloads the registry,
    /// makes a pass of the scheduler, and reports the result. The record of
    /// the schedule on this Mac stays until `empty trash`.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The folder in the Trash, the trash id, the copy of a lower
    ///   layer that applies now, and how to restore it. A corrective for a
    ///   refused move.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let writer = context.writer
        let trashed: [TrashedCopy]
        do {
            trashed = try writer.trash(id: id, layer: nil, at: context.now)
        } catch {
            return .corrective(SchedulesToolText.refusal(of: error))
        }
        try await context.registry.reload()
        await context.runner.tick()
        let layer = trashed.first?.layer ?? .user
        let uncovered = context.catalog.definition(named: id).map { definition in
            AgentsToolWriteText.uncovered(id: id, layer: definition.layer.source)
        }
        return .success(
            AgentsToolWriteText.joined(
                [
                    AgentsToolWriteText.Sentence.trashed.text(
                        id: id, layer: layer, changed: trashed.map(\.url), noun: SchedulesToolText.noun),
                    AgentsToolWriteText.trashIDs(of: trashed)
                ] + [uncovered].compactMap(\.self) + [SchedulesToolText.trashNext]))
    }
}

/// Puts a schedule from the Trash back in its layer (`restore schedule`,
/// aliases `untrash` and `putBack`).
@Generable
@Operation(
    verb: "restore", noun: "schedule",
    description: "Put a schedule from the Trash back in its layer, with a new state on this Mac. A live schedule with the same id in that layer refuses the restore.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesRestore {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String

    /// The trash id of one copy, or `nil` for the newest copy.
    @Guide(description: SchedulesToolGuides.trashID)
    var trashID: String?
}

extension SchedulesRestore {
    /// Puts the copy back in its layer
    /// (``ScheduleWriter/restore(id:trashID:layer:)``), reloads the registry,
    /// starts a new record of the schedule on this Mac
    /// (``ScheduleRunner/renewRecord(of:)``): the firings of the time in the
    /// Trash do not run. Then it reports the schedule with its state.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The folder in its layer and the line of the schedule. A
    ///   corrective when no copy fits, or when a live schedule with the id is
    ///   in the layer of the copy.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let restored: RestoredCopy
        do {
            restored = try context.writer.restore(id: id, trashID: trashID, layer: nil)
        } catch {
            return .corrective(SchedulesToolText.refusal(of: error))
        }
        try await context.registry.reload()
        await context.runner.renewRecord(of: id)
        await context.runner.tick()
        return .success(
            SchedulesToolText.written(
                .restored, id: id, layer: restored.copy.layer, changed: [restored.url],
                line: await context.line(of: id)))
    }
}

/// Deletes schedules in the Trash for good (`empty trash`).
@Generable
@Operation(
    verb: "empty", noun: "trash",
    description: "Delete schedules in the Trash for good, with their state, with no way to restore them. Give ids to delete some of them, or leave them out to delete each one.",
    mount: ToolMount(mode: .runToCompletion), isInferable: false, facts: [.delete])
struct SchedulesEmptyTrash {
    /// The ids and the trash ids of the copies to delete, or `nil` for each
    /// copy.
    @Guide(description: SchedulesToolGuides.ids)
    @OperationParam(aliases: SchedulesAliases.emptyTrashIDNames)
    var ids: [String]?
}

extension SchedulesEmptyTrash {
    /// Deletes the copies for good
    /// (``ScheduleWriter/emptyTrash(ids:layer:)``), and then the record on
    /// this Mac of each deleted schedule that no live schedule has
    /// (``ScheduleRunner/forgetRecords(of:)``). The catalog does not change,
    /// thus the registry does not reload.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The count and each deleted copy, and each id that selects
    ///   no copy. A corrective for an empty list of ids or ids that select no
    ///   copy.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let result: TrashEmptyResult
        do {
            result = try context.writer.emptyTrash(ids: ids, layer: nil)
        } catch {
            return .corrective(SchedulesToolText.refusal(of: error))
        }
        await context.runner.forgetRecords(of: result.deleted.map(\.id))
        return .success(AgentsToolWriteText.emptied(result))
    }
}
