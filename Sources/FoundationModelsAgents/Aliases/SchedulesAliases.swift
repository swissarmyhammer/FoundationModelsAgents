import FoundationModelsExtras

/// The alias table of the `schedules` tool: the noun `schedule` with its
/// Trash (D250, EXTRAS-13; Extras `docs/SHARED-SURFACES.md`, "The catalog
/// column of the Trash").
///
/// The table is the catalog table of Extras
/// (`NounAliasTable.makeCatalog(singular:plural:trash:)` with `trash: true`),
/// with only the names that this tool adds, one time each: the verbs of the
/// operations that only the schedules have, and the names of the fields of a
/// schedule file. No name of the Extras table changes.
enum SchedulesAliases {
    /// The verb aliases that the catalog table of Extras does not have:
    /// `resume` for `enable`, `pause` for `disable`, `cancel` for `trash`, the
    /// verb of the old `cancel schedule`, and the names of `show` and `start`
    /// that the `agents` tool has too (``AgentsAliases/showAndStartVerbs``):
    /// `run` for `start`, and `read` and `fetch` for `show`.
    private static let scheduleVerbs: [String: [String]] = AgentsAliases.showAndStartVerbs.merging([
        "enable": ["resume"],
        "disable": ["pause"],
        "trash": ["cancel"]
    ]) { $1 }

    /// The aliases of the fields of a schedule file, by the key of the file.
    /// The `agents` endpoint reads the same names for the inputs of its
    /// schedules (``AgentsAliases/schedule``).
    static let fieldNames: [String: [String]] = [
        "schedule": [
            "cron", "when", "at", "every", "interval", "frequency", "recurrence", "spec", "expression", "time",
            "timing"
        ],
        "until": [
            "end", "ends", "endAt", "endDate", "endTime", "expires", "expiresAt", "expiry", "stopAt", "deadline",
            "untilDate"
        ],
        "count": [
            "times", "repeat", "repeats", "maxRuns", "runs", "occurrences", "iterations", "limit", "maxCount"
        ],
        "title": ["label", "taskName", "description"],
        "timeZone": ["tz", "zone", "timezone", "timeZoneID", "timeZoneId", "timeZoneName"]
    ]

    /// The names of the `id` of the scheduled tasks before the schedule
    /// files: they stay aliases of the `id` of a schedule, thus no caller
    /// breaks (D86).
    static let taskIDNames = ["taskID", "taskId", "jobID", "jobId"]

    /// The root query of the cursor of the change feed of an endpoint.
    private static let cursorField = "cursor"

    /// The root fields of the `schedules` endpoint that the catalog table of
    /// Extras does not have: `scheduleCursor` for `cursor`, the name of the
    /// cursor of the schedules in the `agents` endpoint, and `startSchedule`,
    /// with `runSchedule`, the alias of the verb `run`. A root field with no
    /// alias of its own is in the table too, so that the aliases of the
    /// parameters reach its `input`.
    private static let endpointRootFields: [String: [String: [String]]] = [
        "Query": [cursorField: ["scheduleCursor"]],
        "Mutation": ["startSchedule": ["runSchedule"]]
    ]

    /// The table of the noun `schedule` of the `schedules` tool and of the
    /// `schedules` endpoint: the fields of a schedule file, the prompt and the
    /// agent get their names, the `id` keeps the names of the scheduled
    /// tasks, and the `id` of `show schedule` and of `schedule(id:)` also
    /// takes `schedule` and `task`, its only field.
    static let schedule = NounAliasTable.makeCatalog(singular: "schedule", plural: "schedules", trash: true)
        .adding(
            verbs: scheduleVerbs,
            parameters: fieldNames.merging([
                "prompt": AgentsAliases.promptNames, "agent": AgentsAliases.scheduleAgentNames,
                NounAliasTable.idParameter: taskIDNames
            ]) { $1 },
            operationParameters: ["show": [NounAliasTable.idParameter: AgentsAliases.loneScheduleIDNames]],
            rootFields: endpointRootFields,
            arguments: ["Query.schedule": [NounAliasTable.idParameter: AgentsAliases.loneScheduleIDNames]])

    /// The aliases of the `ids` of `empty trash` in ``schedule``: `id`. The
    /// noun of the operation is `trash`, which has no table in the resolver,
    /// thus the operation declares them.
    static let emptyTrashIDNames = schedule.operationParameters["empty", default: [:]]["ids", default: []]

    /// The aliases of `layer` in ``schedule``, for example `source`.
    /// `add schedule` declares them, as ``emptyTrashIDNames``.
    static let layerNames = schedule.parameters["layer", default: []]
}
