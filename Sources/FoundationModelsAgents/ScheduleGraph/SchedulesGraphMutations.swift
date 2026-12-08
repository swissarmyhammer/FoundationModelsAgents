import Foundation
import FoundationModelsExtras
import Graphiti

// The mutations of the `schedules` endpoint: one for each write verb of the
// `schedules` tool, each with one `input`. Each mutation runs the request or
// the step of the shared context that its verb runs
// (`SchedulesToolContext+Requests.swift`), then a step of the feed, thus it
// returns after its change is in the change log. `updateSchedule` does the
// work of `edit schedule`, of `enable schedule` and `disable schedule` (with
// `enabled` alone), and of `tag schedule` and `untag schedule` (with `addTags`
// and `removeTags`).

// MARK: - Inputs

/// The `input` object of `addSchedule`: the parameters of `add schedule`.
struct SchedulesGraphAddInput: Codable, Sendable {
    /// The id of the new schedule: the name of its folder.
    let id: ToolkitID

    /// When the schedule fires.
    let schedule: String

    /// The prompt of each firing.
    let prompt: String

    /// The name to show, or `nil`.
    let title: String?

    /// The words of the person, or `nil`.
    let scheduleText: String?

    /// The time zone, or `nil` for the local time zone.
    let timeZone: String?

    /// The agent, or `nil` for the default agent.
    let agent: String?

    /// The end, or `nil`.
    let until: String?

    /// The most firings, or `nil`.
    let count: Int?

    /// `false` for a paused schedule, or `nil`.
    let enabled: Bool?

    /// The tags, or `nil`.
    let tags: [String]?

    /// The folder of a firing, or `nil`.
    let folder: String?

    /// The Mac that fires the schedule: the word `this`, or `nil` for this
    /// Mac.
    let machine: String?

    /// The session to notify, or `nil`.
    let notify: String?

    /// The layer, `user` or `project`, or `nil` for the user layer.
    let layer: String?

    /// The fields of the new file, with the `machine` value of the call.
    var fields: ScheduleFileFields {
        ScheduleFileFields(
            title: title, schedule: schedule, scheduleText: scheduleText, timeZone: timeZone, agent: agent,
            until: until, count: count, enabled: enabled, tags: tags, folder: folder, machine: machine,
            notify: notify, prompt: prompt)
    }
}

/// The `input` object of `updateSchedule`: the parameters of `edit schedule`,
/// and the tags to add and to remove. A field that is `nil` does not change.
struct SchedulesGraphUpdateInput: Codable, Sendable {
    /// The id of the schedule.
    let id: ToolkitID

    /// When the schedule fires, or `nil`.
    let schedule: String?

    /// The prompt of each firing, or `nil`.
    let prompt: String?

    /// The name to show, or `nil`.
    let title: String?

    /// The words of the person, or `nil`.
    let scheduleText: String?

    /// The time zone, or `nil`.
    let timeZone: String?

    /// The agent, or `nil`.
    let agent: String?

    /// The end, or `nil`.
    let until: String?

    /// The most firings, or `nil`.
    let count: Int?

    /// `true` to turn the schedule on, `false` to pause it, or `nil`.
    let enabled: Bool?

    /// The folder of a firing, or `nil`.
    let folder: String?

    /// The Mac that fires the schedule: the word `this`, or `nil`.
    let machine: String?

    /// The session to notify, or `nil`.
    let notify: String?

    /// The keys to remove, or `nil`.
    let removing: [String]?

    /// The tags to add, or `nil`.
    let addTags: [String]?

    /// The tags to remove, or `nil`.
    let removeTags: [String]?

    /// The fields of the edit, with the `machine` value of the call.
    var fields: ScheduleFileFields {
        ScheduleFileFields(
            title: title, schedule: schedule, scheduleText: scheduleText, timeZone: timeZone, agent: agent,
            until: until, count: count, enabled: enabled, folder: folder, machine: machine, notify: notify,
            prompt: prompt)
    }

    /// Whether the input gives only `enabled`: the work of
    /// `enable schedule` or `disable schedule`.
    var changesOnlyEnabled: Bool {
        var fields = fields
        fields.enabled = nil
        return enabled != nil && fields == ScheduleFileFields() && (removing ?? []).isEmpty
            && (addTags ?? []).isEmpty && (removeTags ?? []).isEmpty
    }
}

/// The `input` object of `trashSchedule`: the parameter of `trash schedule`.
struct SchedulesGraphTrashInput: Codable, Sendable {
    /// The id of the schedule.
    let id: ToolkitID
}

/// The `input` object of `startSchedule`: the parameter of `start schedule`.
struct SchedulesGraphStartInput: Codable, Sendable {
    /// The id of the schedule.
    let id: ToolkitID
}

/// The `input` object of `emptyTrash` of the `schedules` endpoint:
/// `EmptyTrashSchedulesInput`, the parameter of `empty trash`.
struct EmptyTrashSchedulesInput: Codable, Sendable {
    /// The copies to delete, or `nil` for each copy. The id of a schedule
    /// selects each copy of it, and a trash id one copy.
    let ids: [ToolkitID]?
}

// MARK: - Resolvers

extension SchedulesGraphResolver {
    /// The kind of the id in a `NOT_FOUND` error.
    static let notFoundKind = "schedule"

    /// Resolves `Mutation.addSchedule`: the write of `add schedule`.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The new schedule.
    /// - Returns: The schedule after the write.
    /// - Throws: The errors of ``mapping(_:)``, or the error of the reload.
    func addSchedule(
        context: SchedulesGraphContext, arguments: AgentsGraphInputArguments<SchedulesGraphAddInput>
    ) async throws -> SchedulesGraphSchedule {
        try context.requireWriteAccess()
        let input = arguments.input
        let request = try await Self.mapping {
            try context.tool.addRequest(id: input.id.text, fields: input.fields, layer: input.layer)
        }
        return try await written(request, context: context)
    }

    /// Resolves `Mutation.updateSchedule`: the write of `enable schedule` or
    /// `disable schedule` for an input with `enabled` alone, and else the
    /// write of `edit schedule` with the tags to add and to remove. An input
    /// that changes nothing writes no file and gives no change.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The schedule and the changes.
    /// - Returns: The schedule after the write.
    /// - Throws: The errors of ``mapping(_:)``, or the error of the reload.
    func updateSchedule(
        context: SchedulesGraphContext, arguments: AgentsGraphInputArguments<SchedulesGraphUpdateInput>
    ) async throws -> SchedulesGraphSchedule {
        try context.requireWriteAccess()
        let input = arguments.input
        let id = input.id.text
        let tool = context.tool
        let request = try await Self.mapping { () async throws -> ScheduleWriteRequest in
            if input.changesOnlyEnabled, let enabled = input.enabled {
                return enabled ? try await tool.enableRequest(id: id) : tool.disableRequest(id: id)
            }
            let tags = try ScheduleWriter.tagEdit(add: input.addTags ?? [], remove: input.removeTags ?? [])
            return try tool.editRequest(id: id, fields: input.fields, removing: input.removing, tags: tags)
        }
        return try await written(request, context: context)
    }

    /// Resolves `Mutation.trashSchedule`: the move of `trash schedule`.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The schedule.
    /// - Returns: The copy in the Trash, with the schedule of a lower layer
    ///   that applies now in `uncovered`.
    /// - Throws: The errors of ``mapping(_:)``, or the error of the reload.
    func trashSchedule(
        context: SchedulesGraphContext, arguments: AgentsGraphInputArguments<SchedulesGraphTrashInput>
    ) async throws -> SchedulesGraphSchedule {
        try context.requireWriteAccess()
        let id = arguments.input.id.text
        let tool = context.tool
        let copies = try await Self.mapping { try await tool.trash(id) }
        await feed.sync()
        guard let copy = copies.last else {
            throw GraphQLToolkitError.notFound(kind: Self.notFoundKind, id: id)
        }
        let catalog = tool.catalog
        let uncovered = Self.uncovered(by: copy, views: await tool.views(of: catalog), in: catalog)
        return SchedulesGraphSchedule(trashed: copy, uncovered: uncovered)
    }

    /// Resolves `Mutation.restoreSchedule`: the work of `restore schedule`.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The schedule, and the trash id of one copy.
    /// - Returns: The schedule after the restore, with a new state on this
    ///   Mac.
    /// - Throws: The errors of ``mapping(_:)``, or the error of the reload.
    func restoreSchedule(
        context: SchedulesGraphContext, arguments: AgentsGraphInputArguments<RestoreAgentInput>
    ) async throws -> SchedulesGraphSchedule {
        try context.requireWriteAccess()
        let input = arguments.input
        let id = input.id.text
        _ = try await Self.mapping { try await context.tool.restore(id, trashID: input.trashID?.text) }
        await feed.sync()
        return try await schedule(id, context: context)
    }

    /// Resolves `Mutation.emptyTrash`: the work of `empty trash`. It is the
    /// only mutation that deletes a schedule.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The required input. Its ids are optional: an empty
    ///     input deletes each copy in the Trash.
    /// - Returns: The count and the ids of the deleted copies.
    /// - Throws: The errors of ``mapping(_:)``.
    func emptyTrash(
        context: SchedulesGraphContext, arguments: AgentsGraphInputArguments<EmptyTrashSchedulesInput>
    ) async throws -> EmptyTrashPayload {
        try context.requireWriteAccess()
        let ids = arguments.input.ids?.map(\.text)
        let result = try await Self.mapping { try await context.tool.emptyTrash(ids: ids) }
        await feed.sync()
        return EmptyTrashPayload(count: result.count, ids: result.deleted.map { ToolkitID($0.id) })
    }

    /// Resolves `Mutation.startSchedule`: the firing of `start schedule`, now
    /// and one time, through the firing seam of the host.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The schedule.
    /// - Returns: The schedule after the firing: `liveRunId` names the run,
    ///   and a firing that could not start a run gives its reason as
    ///   `lastResult`.
    /// - Throws: `NOT_FOUND` for an id that names no schedule that loaded.
    ///   `INVALID_SCHEDULE`, with the corrective of the tool, for a schedule
    ///   that ended, whose run works now, or that this Mac does not fire.
    func startSchedule(
        context: SchedulesGraphContext, arguments: AgentsGraphInputArguments<SchedulesGraphStartInput>
    ) async throws -> SchedulesGraphSchedule {
        try context.requireWriteAccess()
        let id = arguments.input.id.text
        let tool = context.tool
        guard let view = await tool.view(of: id) else {
            throw GraphQLToolkitError.notFound(kind: Self.notFoundKind, id: id)
        }
        let start = await tool.runner.startNow(id)
        await feed.sync()
        if case .corrective(let text) = SchedulesToolText.started(start, of: view) {
            throw SchedulesGraphError.invalidSchedule(message: text)
        }
        return try await schedule(id, context: context)
    }

    // MARK: - Support

    /// Runs a write request, makes a step of the feed, and gives the schedule
    /// after the write.
    ///
    /// - Parameters:
    ///   - request: The write.
    ///   - context: The context of the call.
    /// - Returns: The schedule after the write.
    /// - Throws: The errors of ``mapping(_:)``, or the error of the reload.
    private func written(
        _ request: ScheduleWriteRequest, context: SchedulesGraphContext
    ) async throws -> SchedulesGraphSchedule {
        _ = try await Self.mapping { try await context.tool.perform(request) }
        await feed.sync()
        return try await schedule(request.id, context: context)
    }

    /// Gives the schedule of an id after a write.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - context: The context of the call.
    /// - Returns: The schedule.
    /// - Throws: `INVALID_SCHEDULE` when the file of the id does not load.
    private func schedule(_ id: String, context: SchedulesGraphContext) async throws -> SchedulesGraphSchedule {
        let tool = context.tool
        guard let view = await tool.view(of: id) else {
            throw SchedulesGraphError.invalidSchedule(
                message: "The file of the schedule \"\(id)\" is written, but it does not load. Read diagnostics to "
                    + "see why.")
        }
        return SchedulesGraphSchedule(view, in: tool.catalog)
    }

    /// Runs a step of the shared context, and gives its refusal as a GraphQL
    /// error.
    ///
    /// - Parameter step: The step.
    /// - Returns: The value of the step.
    /// - Throws: `SCHEDULE_EXISTS` for an id that the layer holds, also on a
    ///   restore; `NOT_FOUND` for a schedule or a copy in the Trash that no
    ///   layer holds; `UNEDITABLE_FILE`, `INVALID_TAGS` or `FILE_FAILED` of the
    ///   tags design; `INTERNAL` for a failed file access; and
    ///   `INVALID_SCHEDULE` with the corrective of the tool for each other
    ///   refusal. Each other error goes through.
    static func mapping<Value>(_ step: () async throws -> Value) async throws -> Value {
        do {
            return try await step()
        } catch let refusal as ScheduleInputRefusal {
            throw SchedulesGraphError.invalidSchedule(message: refusal.text)
        } catch let error as ScheduleWriterError {
            throw graphError(of: error)
        }
    }

    /// Gives the GraphQL error of a refusal of the writer.
    ///
    /// - Parameter error: The refusal.
    /// - Returns: The GraphQL error.
    private static func graphError(of error: ScheduleWriterError) -> any Error {
        if let code = error.sharedCode {
            return SchedulesGraphError.shared(code: code, message: error.message)
        }
        switch error {
        case .alreadyExists, .restoreBlocked:
            return SchedulesGraphError.scheduleExists(message: error.message)
        case .notFound(let id, _, _):
            return GraphQLToolkitError.notFound(kind: notFoundKind, id: id)
        case .notInTrash(let ids):
            return GraphQLToolkitError.notFound(kind: "\(notFoundKind) in the Trash", id: ids.joined(separator: ", "))
        case .coordinationFailed, .writeFailed:
            return GraphQLToolkitError.internalFailure(detail: error.message)
        case .invalidID, .layerUnavailable, .notLocal, .uneditableFrontmatter, .invalidFile, .refusedSchedule,
            .untilNotLater, .ended, .cannotRemove, .invalidTags, .fileFailed, .noTrashIDs:
            return SchedulesGraphError.invalidSchedule(message: error.message)
        }
    }
}

extension SchedulesGraphContext {
    /// Refuses a mutation that cannot write: each mutation calls this check
    /// first.
    ///
    /// - Throws: ``SchedulesGraphError/catalogNotLoaded`` before the first load.
    func requireWriteAccess() throws {
        _ = try loadedCatalog()
    }
}
