import FoundationModelsExtras
import Graphiti
import GraphQL

// The schema parts of the schedule mutations of the `agents` endpoint (D251):
// the inputs, the payload of `removeSchedule`, and the three mutation fields.
// The resolvers are in `AgentsGraphScheduleMutations.swift`.

extension AgentsGraphAPI {
    // MARK: Types

    /// The `RemoveSchedulePayload` type.
    ///
    /// - Returns: The type.
    static func removeSchedulePayloadType() -> SchemaType {
        Type(RemoveSchedulePayload.self) {
            Field("id", at: \.id).description("The id of the ended schedule.")
            Field("schedule", at: \.schedule)
                .description("The ended schedule, or null when its session closed at the same time.")
        }
        .description("What removeSchedule ended.")
    }

    /// The `AddScheduleInput` input.
    ///
    /// - Returns: The input.
    static func addScheduleInput() -> SchemaType {
        Input(AddScheduleInput.self) {
            InputField("sessionId", at: \.sessionId)
                .description("The session that owns the schedule and gets the result of each firing.")
            InputField("schedule", at: \.schedule)
                .description(
                    "When to run: a 5-field cron expression, one ISO date and time, an interval such as "
                        + "every 10 minutes, or plain English. The shortest schedule is 1 minute.")
            InputField("prompt", at: \.prompt)
                .description("The full task of each firing. The agent sees only this text.")
            InputField("agent", at: \.agent)
                .description("The id of the agent to run. Omit it for the default agent.")
            InputField("until", at: \.until)
                .description("The time after which a recurring schedule stops. Omit it and count for no end.")
            InputField("count", at: \.count).description("The most firings of a recurring schedule.")
            InputField("title", at: \.title)
                .description("The name to show. Omit it for the agent and the schedule.")
            InputField("timeZone", at: \.timeZone)
                .description("The IANA time zone of the schedule. Omit it for the local time zone.")
        }
        .description("The fields of addSchedule.")
    }

    /// The `UpdateScheduleInput` input.
    ///
    /// - Returns: The input.
    static func updateScheduleInput() -> SchemaType {
        Input(UpdateScheduleInput.self) {
            InputField("id", at: \.id).description("The id of the schedule to change.")
            InputField("schedule", at: \.schedule)
                .description("When to run, as in addSchedule. Omit it for no change.")
            InputField("prompt", at: \.prompt).description("The new task of each firing. Omit it for no change.")
            InputField("agent", at: \.agent).description("The id of the new agent. Omit it for no change.")
            InputField("until", at: \.until).description("The new end. Omit it for no change.")
            InputField("count", at: \.count).description("The new count of firings. Omit it for no change.")
            InputField("title", at: \.title).description("The new name to show. Omit it for no change.")
            InputField("timeZone", at: \.timeZone).description("The new IANA time zone. Omit it for no change.")
            InputField("enabled", at: \.enabled)
                .description(
                    "False pauses the schedule, and true resumes it. The firings of the pause do not run. "
                        + "Omit it for no change.")
        }
        .description("The fields of updateSchedule. A field that you omit does not change.")
    }

    /// The `RemoveScheduleInput` input.
    ///
    /// - Returns: The input.
    static func removeScheduleInput() -> SchemaType {
        Input(RemoveScheduleInput.self) {
            InputField("id", at: \.id).description("The id of the schedule to end.")
        }
        .description("The fields of removeSchedule.")
    }

    // MARK: Mutation fields

    /// The `Mutation.addSchedule` field.
    ///
    /// - Returns: The field.
    static func addScheduleField() -> QueryField {
        Field("addSchedule", at: AgentsGraphResolver.addSchedule) {
            Argument("input", at: \.input).description("The new schedule.")
        }
        .description(
            "Schedules an agent for a session. Gives the schedule, or NOT_FOUND for an unknown session, "
                + "INVALID_SCHEDULE or EXTERNAL_CLIENT_READ_ONLY.")
    }

    /// The `Mutation.updateSchedule` field.
    ///
    /// - Returns: The field.
    static func updateScheduleField() -> QueryField {
        Field("updateSchedule", at: AgentsGraphResolver.updateSchedule) {
            Argument("input", at: \.input).description("The schedule and its changes.")
        }
        .description(
            "Changes the given fields of a schedule, and pauses or resumes it with enabled. Gives the schedule, or "
                + "NOT_FOUND, INVALID_SCHEDULE or EXTERNAL_CLIENT_READ_ONLY. An ended schedule cannot change.")
    }

    /// The `Mutation.removeSchedule` field.
    ///
    /// - Returns: The field.
    static func removeScheduleField() -> QueryField {
        Field("removeSchedule", at: AgentsGraphResolver.removeSchedule) {
            Argument("input", at: \.input).description("The schedule to end.")
        }
        .description(
            "Ends a schedule for good. It stays in schedules with the state ENDED until its session closes, and a "
                + "run that works now goes on. Gives NOT_FOUND or EXTERNAL_CLIENT_READ_ONLY.")
    }
}
