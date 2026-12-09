import FoundationModels
import FoundationModelsExtras
import Operations

/// Makes a new schedule (`add schedule`).
@Generable
@Operation(
    verb: "add", noun: "schedule",
    description: "Make a new schedule: write its SCHEDULE.md in the user or the project layer. It fires on this Mac.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change], exposure: .graphQL)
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
    /// Writes `<layer root>/schedules/<id>/SCHEDULE.md` (``ScheduleWriter``)
    /// with the request of ``SchedulesToolContext/addRequest(id:fields:layer:)``,
    /// reloads the registry, makes a pass of the scheduler, and reports the
    /// schedule with its state on this Mac.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file and the line of the schedule. A corrective for a
    ///   bad layer, a `machine` that is not `this`, or a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let fields = ScheduleFileFields(
            title: title, schedule: schedule, scheduleText: scheduleText, timeZone: timeZone, agent: agent,
            until: until, count: count, enabled: enabled, tags: tags, folder: folder, machine: machine,
            notify: notify, prompt: prompt)
        do {
            return try await context.write(context.addRequest(id: id, fields: fields, layer: layer))
        } catch let refusal as ScheduleInputRefusal {
            return .corrective(refusal.toolAnswer)
        }
    }
}

/// Changes a schedule (`edit schedule`).
@Generable
@Operation(
    verb: "edit", noun: "schedule",
    description: "Change the given fields of a schedule in its SCHEDULE.md, and remove the keys of removing. A field that you leave out does not change.",
    mount: ToolMount(mode: .runToCompletion), facts: [.change], exposure: .graphQL)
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
    /// Writes the given fields and removes the keys of `removing` with the
    /// request of ``SchedulesToolContext/editRequest(id:fields:removing:tags:)``,
    /// in the highest layer that holds the schedule, reloads the registry,
    /// makes a pass of the scheduler, and reports the schedule with its
    /// state.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file and the line of the schedule, or the text that the
    ///   call changes nothing. A corrective for a `machine` that is not
    ///   `this`, or a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let fields = ScheduleFileFields(
            title: title, schedule: schedule, scheduleText: scheduleText, timeZone: timeZone, agent: agent,
            until: until, count: count, enabled: enabled, folder: folder, machine: machine, notify: notify,
            prompt: prompt)
        do {
            return try await context.write(context.editRequest(id: id, fields: fields, removing: removing))
        } catch let refusal as ScheduleInputRefusal {
            return .corrective(refusal.toolAnswer)
        }
    }
}
