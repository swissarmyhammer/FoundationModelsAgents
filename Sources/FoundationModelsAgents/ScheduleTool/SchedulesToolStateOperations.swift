import FoundationModels
import FoundationModelsExtras
import Operations

/// Turns a schedule on (`enable schedule`, alias `resume`).
@Generable
@Operation(
    verb: "enable", noun: "schedule",
    description: "Enable a schedule in its SCHEDULE.md, so that it fires on its schedule again. An ended schedule cannot be enabled.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesEnable {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String
}

extension SchedulesEnable {
    /// Writes `enabled: true` (``ScheduleWriter/enable(id:layer:now:)``),
    /// reloads the registry, makes a pass of the scheduler, and reports the
    /// schedule with its state.
    ///
    /// A schedule that has ended is refused with the corrective of the
    /// writer, which says why and which edit makes it active again. The
    /// scheduler of this Mac decides the end from its record
    /// (``ScheduleRunner/end(of:)``): only the record knows a reached
    /// `count`. The writer refuses the ends that the file shows.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file and the line of the schedule, or the text that it
    ///   is on. A corrective for an ended schedule or a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        if let end = await context.runner.end(of: id), let definition = context.catalog.definition(named: id) {
            return .corrective(
                SchedulesToolText.refusal(of: .ended(id: id, end: end, timeZone: definition.timeZone)))
        }
        let now = context.now
        let unchanged = SchedulesToolText.unchanged(id, already: "is on")
        return try await context.write(id, .enabled, unchanged: unchanged) { writer throws(ScheduleWriterError) in
            try writer.enable(id: id, now: now)
        }
    }
}

/// Pauses a schedule (`disable schedule`, alias `pause`).
@Generable
@Operation(
    verb: "disable", noun: "schedule",
    description: "Pause a schedule in its SCHEDULE.md: it does not fire until you enable it. The firings of the pause do not run.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesDisable {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String
}

extension SchedulesDisable {
    /// Writes `enabled: false` (``ScheduleWriter/disable(id:layer:)``),
    /// reloads the registry, makes a pass of the scheduler, and reports the
    /// schedule with its state.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file and the line of the schedule, or the text that it
    ///   is off. A corrective for a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        try await context.write(id, .disabled, unchanged: SchedulesToolText.unchanged(id, already: "is off")) {
            writer throws(ScheduleWriterError) in
            try writer.disable(id: id)
        }
    }
}

/// Adds tags to a schedule (`tag schedule`, alias `label`).
@Generable
@Operation(
    verb: "tag", noun: "schedule",
    description: "Add tags to a schedule in its SCHEDULE.md, thus #tag in a search or a filter finds it.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesTag {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String

    /// The tags to add.
    @Guide(description: SchedulesToolGuides.tags)
    var tags: [String]
}

extension SchedulesTag {
    /// Adds the tags with the one shared write of the tags design
    /// (``ScheduleWriter/tag(id:with:layer:)``), reloads the registry, and
    /// reports the schedule.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file and the line of the schedule, or the text that it
    ///   has each tag. A corrective for a refused tag or write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        try await context.write(id, .tagged, unchanged: SchedulesToolText.unchanged(id, already: "has each tag")) {
            writer throws(ScheduleWriterError) in
            try writer.tag(id: id, with: tags)
        }
    }
}

/// Removes tags from a schedule (`untag schedule`, alias `unlabel`).
@Generable
@Operation(
    verb: "untag", noun: "schedule",
    description: "Remove tags from a schedule: from its SCHEDULE.md and from its entry in the facts file of the user layer.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesUntag {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String

    /// The tags to remove.
    @Guide(description: SchedulesToolGuides.tags)
    var tags: [String]
}

extension SchedulesUntag {
    /// Removes the tags with the one shared write of the tags design
    /// (``ScheduleWriter/untag(id:removing:layer:)``): from the
    /// `SCHEDULE.md` and from the facts entry. Then it reloads the registry
    /// and reports the schedule.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The files and the line of the schedule, or the text that it
    ///   has none of the tags. A corrective for a refused tag or write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let unchanged = SchedulesToolText.unchanged(id, already: "has none of the tags")
        return try await context.write(id, .untagged, unchanged: unchanged) { writer throws(ScheduleWriterError) in
            try writer.untag(id: id, removing: tags)
        }
    }
}

/// Fires a schedule of this Mac now (`start schedule`, alias `run`).
@Generable
@Operation(
    verb: "start", noun: "schedule",
    description: "Start a run of the agent of a schedule of this Mac now, one time. The schedule does not move.",
    mount: ToolMount(mode: .runToCompletion), facts: [.delegate])
struct SchedulesStart {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String
}

extension SchedulesStart {
    /// Fires the schedule now, one time, through the firing seam of the host
    /// (``ScheduleRunner/startNow(_:)``). Only this Mac fires its schedules,
    /// thus a schedule of another Mac, or of no Mac, starts nothing, and the
    /// answer names the one call that moves it here.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The run and the number of the firing, or why the firing
    ///   could not start a run. A corrective for an id that names no
    ///   schedule that loaded, an ended schedule, a run that works now, or a
    ///   schedule that this Mac does not fire.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        if let corrective = AgentsToolText.blankIDCorrective(id) {
            return corrective
        }
        guard let view = await context.view(of: id) else {
            return context.missing(id)
        }
        return SchedulesToolText.started(await context.runner.startNow(id), of: view)
    }
}
