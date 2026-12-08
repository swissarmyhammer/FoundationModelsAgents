import FoundationModels
import FoundationModelsExtras
import Operations

/// Makes a new schedule (`add schedule`).
@Generable
@Operation(
    verb: "add", noun: "schedule",
    description: "Make a new schedule: write its SCHEDULE.md in the user or the project layer. It fires on this Mac.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesAdd {
    /// The id of the new schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String

    /// When the schedule fires.
    @Guide(description: SchedulesToolGuides.schedule)
    var schedule: String

    /// The prompt of each firing.
    @Guide(description: SchedulesToolGuides.prompt)
    var prompt: String

    /// The name to show, or `nil`.
    @Guide(description: SchedulesToolGuides.title)
    var title: String?

    /// The words of the person, or `nil`.
    @Guide(description: SchedulesToolGuides.scheduleText)
    var scheduleText: String?

    /// The time zone, or `nil`.
    @Guide(description: SchedulesToolGuides.timeZone)
    var timeZone: String?

    /// The agent, or `nil`.
    @Guide(description: SchedulesToolGuides.agent)
    var agent: String?

    /// The end, or `nil`.
    @Guide(description: SchedulesToolGuides.until)
    var until: String?

    /// The most firings, or `nil`.
    @Guide(description: SchedulesToolGuides.count)
    var count: Int?

    /// `false` for a paused schedule, or `nil`.
    @Guide(description: SchedulesToolGuides.enabled)
    var enabled: Bool?

    /// The tags, or `nil`.
    @Guide(description: SchedulesToolGuides.tags)
    var tags: [String]?

    /// The folder of a firing, or `nil`.
    @Guide(description: SchedulesToolGuides.folder)
    var folder: String?

    /// The Mac that fires the schedule, or `nil`.
    @Guide(description: SchedulesToolGuides.machine)
    var machine: String?

    /// The session to notify, or `nil`.
    @Guide(description: SchedulesToolGuides.notify)
    var notify: String?

    /// The layer, or `nil`.
    @Guide(description: SchedulesToolGuides.layer)
    @OperationParam(aliases: SchedulesAliases.layerNames)
    var layer: String?
}

extension SchedulesAdd {
    /// Writes `<layer root>/schedules/<id>/SCHEDULE.md` (``ScheduleWriter``),
    /// reloads the registry, makes a pass of the scheduler, and reports the
    /// schedule with its state on this Mac.
    ///
    /// A call from a session gives the defaults of a session: this Mac when
    /// it gives no `machine`, the user layer when it gives no `layer`, and
    /// the folder of the session as the `folder` of a schedule of the user
    /// layer. A schedule of a project layer starts in its project folder,
    /// thus it gets no folder.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file and the line of the schedule. A corrective for a
    ///   bad layer, a `machine` that is not `this`, or a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let target: AgentWriteLayer
        switch AgentsToolWrite.trashLayerScope(named: layer) {
        case .eachWritableLayer: target = .user
        case .layer(let named): target = named
        case .invalid(let name): return .corrective(AgentsToolWriteText.invalidLayer(name))
        }
        let machineID: String?
        switch context.machine(given: machine) {
        case .success(let given): machineID = given ?? context.machine
        case .failure(let refusal): return .corrective(refusal.text)
        }
        let sessionFolder = target == .user ? context.sessionFolder?.path : nil
        let fields = ScheduleFileFields(
            title: title, schedule: schedule, scheduleText: scheduleText, timeZone: timeZone, agent: agent,
            until: until, count: count, enabled: enabled, tags: tags, folder: folder ?? sessionFolder,
            machine: machineID, notify: notify, prompt: prompt)
        let now = context.now
        return try await context.write(id, .added, layer: target) { writer throws(ScheduleWriterError) in
            try writer.add(id: id, fields: fields, layer: target, now: now)
        }
    }
}

/// Changes a schedule (`edit schedule`).
@Generable
@Operation(
    verb: "edit", noun: "schedule",
    description: "Change the given fields of a schedule in its SCHEDULE.md, and remove the keys of removing. A field that you leave out does not change.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change])
struct SchedulesEdit {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String

    /// When the schedule fires, or `nil`.
    @Guide(description: SchedulesToolGuides.schedule)
    var schedule: String?

    /// The prompt of each firing, or `nil`.
    @Guide(description: SchedulesToolGuides.prompt)
    var prompt: String?

    /// The name to show, or `nil`.
    @Guide(description: SchedulesToolGuides.title)
    var title: String?

    /// The words of the person, or `nil`.
    @Guide(description: SchedulesToolGuides.scheduleText)
    var scheduleText: String?

    /// The time zone, or `nil`.
    @Guide(description: SchedulesToolGuides.timeZone)
    var timeZone: String?

    /// The agent, or `nil`.
    @Guide(description: SchedulesToolGuides.agent)
    var agent: String?

    /// The end, or `nil`.
    @Guide(description: SchedulesToolGuides.until)
    var until: String?

    /// The most firings, or `nil`.
    @Guide(description: SchedulesToolGuides.count)
    var count: Int?

    /// `true` to turn the schedule on, `false` to pause it, or `nil`.
    @Guide(description: SchedulesToolGuides.enabled)
    var enabled: Bool?

    /// The folder of a firing, or `nil`.
    @Guide(description: SchedulesToolGuides.folder)
    var folder: String?

    /// The Mac that fires the schedule, or `nil`.
    @Guide(description: SchedulesToolGuides.machine)
    var machine: String?

    /// The session to notify, or `nil`.
    @Guide(description: SchedulesToolGuides.notify)
    var notify: String?

    /// The keys to remove, or `nil`.
    @Guide(description: SchedulesToolGuides.removing)
    var removing: [String]?
}

extension SchedulesEdit {
    /// Writes the given fields and removes the keys of `removing`
    /// (``ScheduleWriter/edit(id:fields:removing:tags:layer:now:)``), in the
    /// highest layer that holds the schedule, reloads the registry, makes a
    /// pass of the scheduler, and reports the schedule with its state.
    ///
    /// An edit never turns a schedule on by itself: only `enabled: true`
    /// does. `machine: "this"` writes the id of this Mac, thus one call moves
    /// a schedule of another Mac, or of no Mac, here. An edit of `until`,
    /// `count` or `schedule` can make an ended schedule active again.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file and the line of the schedule, or the text that the
    ///   call changes nothing. A corrective for a `machine` that is not
    ///   `this`, or a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let machineID: String?
        switch context.machine(given: machine) {
        case .success(let given): machineID = given
        case .failure(let refusal): return .corrective(refusal.text)
        }
        let fields = ScheduleFileFields(
            title: title, schedule: schedule, scheduleText: scheduleText, timeZone: timeZone, agent: agent,
            until: until, count: count, enabled: enabled, folder: folder, machine: machineID, notify: notify,
            prompt: prompt)
        let keys = Set(removing ?? [])
        let now = context.now
        let unchanged = SchedulesToolText.unchanged(id, already: "has each value")
        return try await context.write(id, .edited, unchanged: unchanged) { writer throws(ScheduleWriterError) in
            try writer.edit(id: id, fields: fields, removing: keys, now: now)
        }
    }
}
