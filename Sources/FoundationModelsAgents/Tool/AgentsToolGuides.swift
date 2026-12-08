import FoundationModelsExtras
import FoundationModelsSkills

/// The guides of the parameters that more than one operation of the `agents`
/// tool declares.
///
/// The schema of the tool has one field for each parameter name. When the guides
/// of a parameter differ, `SchemaFusion` writes each guide with the names of its
/// operations, and the schema is longer in each session. Thus each operation
/// uses the same constant, and each text is true for each operation that has the
/// parameter.
enum AgentsToolGuides {
    /// The guide of `id`.
    static let id =
        "For check agent, cancel agent and send agent: the id of the run. check agent with no id "
        + "gives each run that you started. For an operation on a schedule: the id of the scheduled "
        + "agent. Else: the id of the agent, the name of its folder."

    /// The guide of `name`.
    static let name =
        "For start agent: the name of the agent to start. For add agent and edit agent, optional: "
        + "the name to show. add agent with no name uses the id."

    /// The guide of `prompt`.
    static let prompt =
        "The full task. The agent sees only this text."

    /// The guide of `message`.
    static let message =
        "The full text of the message. The receiver sees only this text."

    /// The guide of `schedule`.
    static let schedule =
        "When to run: a 5-field cron expression (0 9 * * 1-5), one ISO date and time "
        + "(2026-11-10T09:00), an interval (every 10 minutes), or plain English (weekdays at 9 AM). "
        + "The shortest schedule is 1 minute."

    /// The guide of `agent`.
    static let agent =
        "Optional. The name of the agent to run. schedule agent with no agent runs the default agent."

    /// The guide of `until`.
    static let until =
        "Optional. An ISO date and time after which the task stops. schedule agent with no until has "
        + "no end."

    /// The guide of `timeZone`.
    static let timeZone =
        "Optional. An IANA time zone, for example America/New_York. The default of schedule agent is "
        + "the local time zone."

    /// The guide of `limit`: true for `find agents`, `search agents`,
    /// `list agents`, `list schedules` and `list diagnostics`.
    static let limit = ListPaging.limitText

    /// The guide of `cursor`: true for `search agents`, `list agents`,
    /// `list schedules` and `list diagnostics`.
    static let cursor =
        ListPaging.cursorText + " Give the other parameters of the call before again, for example the same query."

    /// The guide of `filter`: true for `list agents` and `list schedules`.
    /// The metadata registry gives the query syntax.
    static let filter = SearchQuery.syntaxSummary + " The list has only the items that pass each term."

    /// The guide of `sessionId`.
    static let sessionId =
        "Optional. The id of the session that owns the scheduled agents. Leave it out for your "
        + "session. Only list schedules takes the id of a different session."
}
