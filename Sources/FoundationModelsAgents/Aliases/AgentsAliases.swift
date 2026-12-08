import FoundationModelsExtras

/// The alias tables of the nouns `agent` and `schedule` (D250, EXTRAS-13).
///
/// This is the one place of the names. The resolver of the `agents` tool
/// reads ``toolNouns``, and the `agents` endpoint reads ``endpointNouns``.
/// Each table starts from the catalog contract
/// (`NounAliasTable.makeCatalog(singular:plural:)`, D251) and adds only the
/// names that the contract does not have.
enum AgentsAliases {
    /// The canonical name of the key of an item.
    static let idParameter = "id"

    /// The parameter of `start agent` that holds the id of the agent.
    /// `show agent`, `trash agent`, `restore agent`, `enable agent` and
    /// `disable agent` take it as an alias of their `id`.
    ///
    /// In `add agent` and `edit agent` of the tool, and in the inputs
    /// `AddAgentInput` and `UpdateAgentInput` of the endpoint, `name` is the
    /// display name, and never an alias of `id`.
    static let nameParameter = "name"

    /// The aliases of the `id` of an agent where no display name is: `name`.
    /// `show agent`, `trash agent`, `restore agent`, `enable agent`,
    /// `disable agent`, `tag agent` and `untag agent` of the tool declare them
    /// on their `id`. In the endpoint, the `id` of `Query.agent`,
    /// `Mutation.trashAgent` and `Mutation.restoreAgent` takes them.
    static let idNamesWithNoDisplayName = [nameParameter]

    /// The parameter of `schedule agent` and of `edit schedule` that holds the
    /// id of the agent, and the field of the same inputs of the endpoint.
    private static let agentParameter = "agent"

    /// The names of the id of an agent in other agent tools, for example
    /// `subagentType`. They are aliases of the `id` of ``agent``, and they name
    /// only an agent, never a run (``agentOnlyNames``).
    private static let otherToolIDNames = ["agentType", "subagent", "subagentType"]

    /// The parameter that holds the name to show of a schedule.
    private static let titleParameter = "title"

    /// The one name of the agent that only a schedule takes.
    static let workerName = "worker"

    /// The name that is the `id` of a schedule, and the `title` of a new one.
    private static let scheduleNameParameter = "scheduleName"

    /// The names of the `id` of a schedule where the `id` is the only field,
    /// for example in `show schedule` and `removeSchedule`. In `edit schedule`
    /// and `updateSchedule`, `schedule` is the schedule text, and `task` is an
    /// alias of the prompt. The operations of the tool declare these names on
    /// their `id`.
    static let loneScheduleIDNames = ["schedule", "task"]

    /// The aliases of the fields of a schedule that no operation on an agent
    /// has, except `schedule agent`.
    private static let scheduleFields: [String: [String]] = [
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
        titleParameter: ["label", "taskName", "description"],
        "timeZone": ["tz", "zone", "timezone", "timeZoneID", "timeZoneId", "timeZoneName"]
    ]

    /// The aliases of the prompt of a schedule. `schedule agent` declares the
    /// same names on its `prompt`: the table of the agents does not have them,
    /// because it also reaches the `prompt` of `start agent`.
    static let promptNames = ["task", "message", "instructions", "instruction", "text", "query", "job"]

    /// The other names that the catalog contract does not have, for the two
    /// nouns: those of the verbs that run work, and `read` and `fetch` for
    /// `show`.
    private static let sharedVerbs: [String: [String]] = [
        "show": ["read", "fetch"],
        "start": ["run"],
        "cancel": ["stop"],
    ]

    /// The verb aliases that only the noun `agent` has: `status` for `check`,
    /// the verb that reads a run.
    private static let agentVerbs: [String: [String]] = ["check": ["status"]]

    /// The table of the noun `agent`.
    ///
    /// The `id` takes the names of other agent tools too, for example
    /// `subagentType`. `name` is an alias of `id` only where no display name
    /// is: in `Query.agent`, `Mutation.trashAgent` and `Mutation.restoreAgent`.
    ///
    /// The noun has the Trash (`trash: true`): the table of Extras gives
    /// `trash` (aliases `remove`, `delete`, `rm`, `del`), `restore` (aliases
    /// `untrash`, `putBack`), `empty trash`, and their root fields.
    static let agent: NounAliasTable = {
        var table = NounAliasTable.makeCatalog(singular: "agent", plural: "agents", trash: true)
            .adding(verbs: sharedVerbs).adding(verbs: agentVerbs)
        let catalogNames = table.parameters[idParameter, default: []].filter { $0 != nameParameter }
        table.parameters[idParameter] = [agentParameter] + catalogNames + otherToolIDNames
        for coordinate in ["Query.agent", "Mutation.trashAgent", "Mutation.restoreAgent"] {
            table.arguments[coordinate, default: [:]][idParameter, default: []]
                .append(contentsOf: idNamesWithNoDisplayName)
        }
        return table
    }()

    /// The table of the noun `schedule`.
    ///
    /// `schedule` is the second noun of the `agents` endpoint. `diagnostics`,
    /// `cursor` and `changes` are fields of the agents, thus this table has
    /// `scheduleCursor` and `scheduleChanges` in their place, and no
    /// diagnostics.
    ///
    /// The names of the schedule operations come before the names of the
    /// contract in the aliases of the `id`. Thus a call with `taskID` and a
    /// `name` finds the schedule by its `taskID`.
    ///
    /// The names of an agent, for example `agentName`, name the `agent` of a
    /// schedule, never its `id`. `name` and `scheduleName` name the `id`. The
    /// input of `addSchedule` has no `id`, thus there `name` is the `agent`
    /// and `scheduleName` is the `title`, as in `schedule agent`.
    ///
    /// The page of `schedules` keeps the aliases of the contract: `limit` for
    /// `first` and `cursor` for `after`.
    static let schedule: NounAliasTable = {
        var table = NounAliasTable.makeCatalog(singular: "schedule", plural: "schedules").adding(verbs: sharedVerbs)
        let idNames = ["scheduleID", "scheduleId", "taskID", "taskId", "jobID", "jobId"]
        let catalogNames = table.parameters[idParameter, default: []].filter { !idNames.contains($0) }
        table.parameters[idParameter] = idNames + catalogNames
        table.parameters.merge(scheduleFields) { existing, added in existing + added }
        table.parameters["prompt"] = promptNames
        table.parameters[agentParameter] =
            agent.parameters[idParameter, default: []].filter { $0 != agentParameter } + [workerName]
        table.rootFields["Query"]?["diagnostics"] = nil
        table.rootFields["Query"]?["cursor"] = nil
        table.rootFields["Query"]?["scheduleCursor"] = []
        table.rootFields["Subscription"] = ["scheduleChanges": ["schedulesChanges"]]
        let listField = "Query.\(table.plural)"
        table.arguments = [
            listField: table.arguments[listField, default: [:]],
            "Query.schedule": [idParameter: loneScheduleIDNames],
            "Mutation.addSchedule": [agentParameter: [nameParameter], titleParameter: [scheduleNameParameter]],
            "Mutation.removeSchedule": [idParameter: loneScheduleIDNames],
            "Subscription.scheduleChanges": ["after": ["since"]]
        ]
        return table
    }()

    /// The verb `trash` of ``agent``.
    private static let trashVerb = "trash"

    /// Each alias of the verb `trash` of ``agent`` (`remove`, `delete`, `rm`,
    /// `del`), to `trash`, as the table of Extras gives them.
    ///
    /// The resolver of the tool merges the verb aliases of its tables, and a
    /// later table wins. The table of ``schedule`` has no Trash yet (the
    /// `schedules` tool, card S5, gives it one), and its verb `remove` has the
    /// aliases `delete`, `rm` and `del` too. The resolver takes these pairs
    /// last, thus `delete agent` is `trash agent`. The tool maps each write op
    /// with the noun `schedule` before the resolver, thus `delete schedule`
    /// stays `cancel schedule`.
    static let trashVerbAliases: [String: String] = Dictionary(
        uniqueKeysWithValues: agent.verbs[trashVerb, default: []].map { ($0, trashVerb) })

    /// The aliases of the `ids` of `empty trash` in the table of ``agent``:
    /// `id`. The noun of the operation is `trash`, which has no table in the
    /// resolver, thus the operation declares them.
    static let emptyTrashIDNames = agent.operationParameters["empty", default: [:]]["ids", default: []]

    /// The aliases of `layer` in the table of ``agent``, for example `source`.
    /// `empty trash` declares them, as ``emptyTrashIDNames``.
    static let layerNames = agent.parameters["layer", default: []]

    /// The aliases of the `id` of ``agent``. `start agent` declares them on
    /// its `name`.
    static let agentIDAliases = agent.parameters[idParameter, default: []]

    /// Each name that `start agent` takes for its agent: `name`, and
    /// ``agentIDAliases``. `show agent`, `trash agent`, `restore agent`, `enable agent` and
    /// `disable agent` take them as aliases of their `id`.
    static let agentNames = [nameParameter] + agentIDAliases

    /// Each alias of the `id` of an operation on one schedule whose only field
    /// is the `id`, for example `show schedule`.
    static let scheduleNames = loneScheduleIDNames + schedule.parameters[idParameter, default: []]

    /// Each key of the `id` of `add agent` and `edit agent`: `id` and its
    /// aliases. `name` is not one of them.
    static let idKeys = [idParameter] + agentIDAliases

    /// The names of an agent that name only an agent, never a run.
    static let agentOnlyNames = ["agentName"] + otherToolIDNames

    /// The canonical verbs of the operations on an agent whose `id` is the id
    /// of the agent.
    static let agentIDVerbs = ["show", "add", "edit", "trash", "restore", "enable", "disable", "tag", "untag"]

    /// The tables that the endpoint reads.
    static let endpointNouns = [agent, schedule]

    /// The tables that the resolver of the tool reads: ``agent`` with the
    /// parameter names of `schedule agent`, and ``schedule``.
    ///
    /// `schedule agent` takes the id of its agent in `agent`, thus this
    /// parameter gets the aliases of the `id` too. `start agent` takes the id
    /// in `name`, and declares ``agentIDAliases`` on the operation
    /// (``StartAgent``). They are not in the table: `name` of `add agent` and
    /// `edit agent` is the display name, and an alias of the `id` must not
    /// fill it.
    /// `schedule agent` also takes the aliases of the fields of a schedule.
    ///
    /// The id of `check agent`, `cancel agent` and `send agent` is the id of a
    /// run. Thus the names of an agent that are not also the name of a run
    /// (``agentOnlyNames``) are aliases of the `id` only for the verbs whose
    /// `id` is an agent (``agentIDVerbs``), in `operationParameters`. `agent`,
    /// `agentId` and `agentID` stay aliases of the `id` of each verb.
    static let toolNouns: [NounAliasTable] = {
        var table = agent
        table.parameters[idParameter] = table.parameters[idParameter, default: []].filter { name in
            !agentOnlyNames.contains(name)
        }
        for verb in agentIDVerbs {
            table.operationParameters[verb, default: [:]][idParameter, default: []].append(contentsOf: agentOnlyNames)
        }
        table.parameters[agentParameter] = agentNames.filter { $0 != agentParameter } + [workerName]
        table.parameters.merge(scheduleFields) { existing, added in existing + added }
        table.parameters[titleParameter, default: []].append(scheduleNameParameter)
        return [table, schedule]
    }()
}
