import FoundationModelsExtras
import Graphiti

// The schema parts of the mutations of the `schedules` endpoint: the inputs,
// the payload of `emptyTrash`, and the mutation fields. The resolvers are in
// `SchedulesGraphMutations.swift`. The text of each input field is the guide
// of the parameter of the `schedules` tool with the same name.

extension SchedulesGraphAPI {
    // MARK: Types

    /// The `EmptyTrashPayload` type.
    ///
    /// - Returns: The type.
    static func emptyTrashPayloadType() -> SchemaType {
        Type(EmptyTrashPayload.self) {
            Field("count", at: \.count)
                .description("The count of the deleted folders of the Trash, also the ones that were not readable.")
            Field("ids", at: \.ids).description("The id of the schedule of each deleted copy, newest first.")
        }
        .description("What emptyTrash deleted for good.")
    }

    /// The `AddScheduleInput` input: the parameters of `add schedule`.
    ///
    /// - Returns: The input.
    static func addInput() -> SchemaType {
        Input(SchedulesGraphAddInput.self, as: "AddScheduleInput") {
            InputField("id", at: \.id).description(SchedulesToolGuides.id)
            InputField("schedule", at: \.schedule).description(SchedulesToolGuides.schedule)
            InputField("prompt", at: \.prompt).description(SchedulesToolGuides.prompt)
            InputField("title", at: \.title).description(SchedulesToolGuides.title)
            InputField("scheduleText", at: \.scheduleText).description(SchedulesToolGuides.scheduleText)
            InputField("timeZone", at: \.timeZone).description(SchedulesToolGuides.timeZone)
            InputField("agent", at: \.agent).description(SchedulesToolGuides.agent)
            InputField("until", at: \.until).description(SchedulesToolGuides.until)
            InputField("count", at: \.count).description(SchedulesToolGuides.count)
            InputField("enabled", at: \.enabled).description(SchedulesToolGuides.enabled)
            InputField("tags", at: \.tags).description(SchedulesToolGuides.tags)
            InputField("folder", at: \.folder).description(SchedulesToolGuides.folder)
            InputField("machine", at: \.machine).description(SchedulesToolGuides.machine)
            InputField("notify", at: \.notify).description(SchedulesToolGuides.notify)
            InputField("layer", at: \.layer).description(SchedulesToolGuides.layer)
        }
        .description("The fields of addSchedule: the parameters of add schedule.")
    }

    /// The `UpdateScheduleInput` input: the parameters of `edit schedule`,
    /// and the tags to add and to remove.
    ///
    /// - Returns: The input.
    static func updateInput() -> SchemaType {
        Input(SchedulesGraphUpdateInput.self, as: "UpdateScheduleInput") {
            InputField("id", at: \.id).description(SchedulesToolGuides.id)
            InputField("schedule", at: \.schedule).description(SchedulesToolGuides.schedule)
            InputField("prompt", at: \.prompt).description(SchedulesToolGuides.prompt)
            InputField("title", at: \.title).description(SchedulesToolGuides.title)
            InputField("scheduleText", at: \.scheduleText).description(SchedulesToolGuides.scheduleText)
            InputField("timeZone", at: \.timeZone).description(SchedulesToolGuides.timeZone)
            InputField("agent", at: \.agent).description(SchedulesToolGuides.agent)
            InputField("until", at: \.until).description(SchedulesToolGuides.until)
            InputField("count", at: \.count).description(SchedulesToolGuides.count)
            InputField("enabled", at: \.enabled)
                .description(
                    SchedulesToolGuides.enabled + " With enabled alone, the call is enable schedule or disable "
                        + "schedule.")
            InputField("folder", at: \.folder).description(SchedulesToolGuides.folder)
            InputField("machine", at: \.machine).description(SchedulesToolGuides.machine)
            InputField("notify", at: \.notify).description(SchedulesToolGuides.notify)
            InputField("removing", at: \.removing).description(SchedulesToolGuides.removing)
            InputField("addTags", at: \.addTags).description("The tags to add, as tag schedule adds them.")
            InputField("removeTags", at: \.removeTags)
                .description("The tags to remove, as untag schedule removes them.")
        }
        .description("The fields of updateSchedule. A field that you omit does not change.")
    }

    /// The `TrashScheduleInput` input.
    ///
    /// - Returns: The input.
    static func trashInput() -> SchemaType {
        Input(SchedulesGraphTrashInput.self, as: "TrashScheduleInput") {
            InputField("id", at: \.id).description(SchedulesToolGuides.id)
        }
        .description("The fields of trashSchedule.")
    }

    /// The `StartScheduleInput` input.
    ///
    /// - Returns: The input.
    static func startInput() -> SchemaType {
        Input(SchedulesGraphStartInput.self, as: "StartScheduleInput") {
            InputField("id", at: \.id).description(SchedulesToolGuides.id)
        }
        .description("The fields of startSchedule.")
    }

    /// The `RestoreScheduleInput` input.
    ///
    /// - Returns: The input.
    static func restoreInput() -> SchemaType {
        Input(RestoreAgentInput.self, as: "RestoreScheduleInput") {
            InputField("id", at: \.id).description(SchedulesToolGuides.id)
            InputField("trashID", at: \.trashID).description(SchedulesToolGuides.trashID)
        }
        .description("The fields of restoreSchedule.")
    }

    /// The `EmptyTrashInput` input.
    ///
    /// - Returns: The input.
    static func emptyTrashInput() -> SchemaType {
        Input(EmptyTrashInput.self) {
            InputField("ids", at: \.ids).description(SchedulesToolGuides.ids)
        }
        .description("The fields of emptyTrash.")
    }

    // MARK: Mutation fields

    /// The `Mutation.addSchedule` field.
    ///
    /// - Returns: The field.
    static func addScheduleField() -> QueryField {
        Field("addSchedule", at: SchedulesGraphResolver.addSchedule) {
            Argument("input", at: \.input).description("The new schedule.")
        }
        .description(
            "Makes a new schedule, as add schedule does: its SCHEDULE.md in the user or the project layer, on this "
                + "Mac. Gives SCHEDULE_EXISTS, INVALID_SCHEDULE or EXTERNAL_CLIENT_READ_ONLY for a refused add.")
    }

    /// The `Mutation.updateSchedule` field.
    ///
    /// - Returns: The field.
    static func updateScheduleField() -> QueryField {
        Field("updateSchedule", at: SchedulesGraphResolver.updateSchedule) {
            Argument("input", at: \.input).description("The schedule and the changes.")
        }
        .description(
            "Changes the given fields of a schedule and removes the keys of removing, as edit schedule does; "
                + "enabled alone enables or pauses it, as enable schedule and disable schedule do; addTags and "
                + "removeTags tag and untag it. Gives NOT_FOUND, INVALID_SCHEDULE, UNEDITABLE_FILE, INVALID_TAGS, "
                + "FILE_FAILED or EXTERNAL_CLIENT_READ_ONLY for a refused change.")
    }

    /// The `Mutation.trashSchedule` field.
    ///
    /// - Returns: The field.
    static func trashScheduleField() -> QueryField {
        Field("trashSchedule", at: SchedulesGraphResolver.trashSchedule) {
            Argument("input", at: \.input).description("The schedule to move to the Trash.")
        }
        .description(
            "Moves a schedule folder to the Trash of its layer, as trash schedule does: it does not fire. Gives "
                + "the copy in the Trash, with the schedule of a lower layer that applies now in uncovered. Gives "
                + "NOT_FOUND or EXTERNAL_CLIENT_READ_ONLY for a refused move.")
    }

    /// The `Mutation.restoreSchedule` field.
    ///
    /// - Returns: The field.
    static func restoreScheduleField() -> QueryField {
        Field("restoreSchedule", at: SchedulesGraphResolver.restoreSchedule) {
            Argument("input", at: \.input).description("The schedule to put back.")
        }
        .description(
            "Puts a schedule from the Trash back in its layer, with a new state on this Mac, as restore schedule "
                + "does. Gives NOT_FOUND for a copy that the Trash does not hold, SCHEDULE_EXISTS when the layer of "
                + "the copy holds the id, or EXTERNAL_CLIENT_READ_ONLY.")
    }

    /// The `Mutation.emptyTrash` field.
    ///
    /// - Returns: The field.
    static func emptyTrashField() -> QueryField {
        Field("emptyTrash", at: SchedulesGraphResolver.emptyTrash) {
            Argument("input", at: \.input).description(
                "The schedules in the Trash to delete. Each field is optional: an empty input deletes each.")
        }
        .description(
            "Deletes schedules in the Trash for good, with their state, as empty trash does: there is no way to "
                + "restore them. Gives NOT_FOUND when the ids select no copy, or INVALID_SCHEDULE or "
                + "EXTERNAL_CLIENT_READ_ONLY.")
    }

    /// The `Mutation.startSchedule` field.
    ///
    /// - Returns: The field.
    static func startScheduleField() -> QueryField {
        Field("startSchedule", at: SchedulesGraphResolver.startSchedule) {
            Argument("input", at: \.input).description("The schedule to fire now.")
        }
        .description(
            "Starts a run of the agent of a schedule of this Mac now, one time, as start schedule does. The "
                + "schedule does not move. Gives the schedule: liveRunId names the run, and lastResult tells why a "
                + "firing could not start a run. Gives NOT_FOUND, INVALID_SCHEDULE for a schedule that ended, "
                + "whose run works now or that this Mac does not fire, or EXTERNAL_CLIENT_READ_ONLY.")
    }
}
