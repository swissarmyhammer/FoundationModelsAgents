import FoundationModelsExtras
import Graphiti
import GraphQL

// The schema parts of the schedules of the `agents` endpoint (D251). The
// types and the resolvers are in `AgentsGraphSchedules.swift`.

extension AgentsGraphAPI {
    // MARK: Types

    /// The `ScheduleState` enum.
    ///
    /// - Returns: The enum.
    static func scheduleStateEnum() -> SchemaType {
        Enum(AgentsGraphScheduleState.self, as: "ScheduleState") {
            Value(.active).description("The schedule fires.")
            Value(.paused).description("The schedule does not fire until it is enabled.")
            Value(.ended).description("The schedule does not fire again.")
        }
        .description("The state of a schedule.")
    }

    /// The `Schedule` type.
    ///
    /// - Returns: The type.
    static func scheduleType() -> SchemaType {
        Type(AgentsGraphSchedule.self, as: "Schedule") {
            Field("id", at: \.id).description("The id of the schedule.")
            Field("sessionId", at: \.sessionId)
                .description("The session that gets the result of each firing, or null for the host.")
            Field("title", at: \.title)
                .description("The name to show. The agent and the schedule when no title was given.")
            Field("agent", at: \.agent).description("The id of the agent of each firing.")
            Field("prompt", at: \.prompt).description("The full task of each firing.")
            Field("schedule", at: \.schedule)
                .description("When the schedule fires: a cron expression, one date and time, or an interval.")
            Field("timeZone", at: \.timeZone).description("The IANA time zone of the schedule.")
            Field("until", at: \.until).description("The time after which the schedule stops, or null.")
            Field("count", at: \.count).description("The most firings, or null.")
            Field("enabled", at: \.enabled)
                .description("True when the state is ACTIVE. False for a paused or an ended schedule.")
            Field("state", at: \.state).description("The state of the schedule.")
            Field("endReason", at: \.endReason)
                .description("Why the schedule ended, or null while it has not ended.")
            Field("nextFiring", at: \.nextFiring)
                .description("The time of the next firing, or null after the end. A paused schedule does not fire at it.")
            Field("runCount", at: \.runCount).description("The count of firings that started a run.")
            Field("skippedCount", at: \.skippedCount)
                .description("The count of firings that were skipped, because the run before still worked.")
            Field("missedCount", at: \.missedCount)
                .description("The count of firings that were missed while the computer slept or the process was down.")
            Field("lastResult", at: \.lastResult)
                .description("The full result of the last firing that ended, or null before the first.")
        }
        .description("One scheduled agent: an agent, a prompt and a schedule. It belongs to one session.")
    }

    /// The `ScheduleChange` type: the shared change shape of the toolkit,
    /// ``IDChange``, for the noun `Schedule`.
    ///
    /// - Returns: The type.
    static func scheduleChangeType() -> SchemaType {
        Type(AgentsGraphScheduleChange.self, as: "ScheduleChange") {
            Field("cursor", at: \.change.cursor).description("The cursor that resumes after this change.")
            Field("at", at: \.change.at).description("The time of the change.")
            Field("added", at: \.change.added)
                .description("The ids of the added or restored schedules. Query schedule(id:) for each.")
            Field("changed", at: \.change.changed)
                .description("The ids of the changed schedules. Query schedule(id:) for each.")
            Field("removed", at: \.change.removed)
                .description("The ids of the schedules whose session or runner closed. They need no query.")
        }
        .description("One change of the schedules: an add, a pause, a resume, a firing, a result, an end or a restore.")
    }

    // MARK: Query fields

    /// The `Query.scheduleCursor` field.
    ///
    /// - Returns: The field.
    static func scheduleCursorField() -> QueryField {
        Field("scheduleCursor", at: AgentsGraphResolver.scheduleCursor)
            .description(
                GraphQLChangeFeedText.makeCursor(cursorField: "scheduleCursor", changesField: "scheduleChanges"))
    }

    /// The `Query.schedules(first:after:sessionId:filter:)` field.
    ///
    /// - Returns: The field.
    static func schedulesField() -> QueryField {
        Field("schedules", at: AgentsGraphResolver.schedules) {
            Argument(GraphQLPage.firstArgument, at: \.first).defaultValue(ListPaging.defaultSize)
                .description(ListPaging.firstText)
            Argument(GraphQLPage.afterArgument, at: \.after).description(ListPaging.afterText)
            Argument("sessionId", at: \.sessionId)
                .description("The session whose schedules to give. Omit it for each session.")
            Argument("filter", at: \.filter).description(AgentsToolGuides.filter)
        }
        .description(
            "One page of the schedules of each session, oldest first. With a sessionId, only those of the session. "
                + "With a filter, only the schedules that pass it. Gives INVALID_QUERY for a filter that does not parse.")
    }

    /// The `Query.schedule(id:)` field.
    ///
    /// - Returns: The field.
    static func scheduleField() -> QueryField {
        Field("schedule", at: AgentsGraphResolver.schedule) {
            Argument("id", at: \.id).description("The id of the schedule.")
        }
        .description("One schedule, or null when no schedule has the id.")
    }

    // MARK: Subscription fields

    /// The `Subscription.scheduleChanges(after:)` field: one
    /// ``AgentsGraphScheduleChange`` for each entry of the change log of the
    /// schedules.
    ///
    /// - Returns: The field.
    static func scheduleChangesField() -> QueryField {
        SubscriptionField(
            scheduleChangesFieldName,
            at: { (entry: ChangeLogEntry<ChangedIDs>) in
                { (_: AgentsGraphContext, _: AgentsGraphChangesArguments) async throws -> AgentsGraphScheduleChange in
                    AgentsGraphScheduleChange(change: IDChange(entry))
                }
            },
            atSub: AgentsGraphResolver.scheduleChanges
        ) {
            Argument(cursorArgumentName, at: \.after)
                .description(
                    "The cursor to resume after, from scheduleCursor or a change. Omit it for the new changes only.")
        }
        .description("One change for each change of a schedule. A cursor that cannot resume gives RESYNC_REQUIRED.")
    }
}
