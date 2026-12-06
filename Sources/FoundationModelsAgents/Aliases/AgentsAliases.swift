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
    private static let idParameter = "id"

    /// The parameter of the tool that holds the id of an agent: the field of
    /// `start agent`, `add agent`, `edit agent` and `remove agent`.
    ///
    /// In the inputs `AddAgentInput` and `UpdateAgentInput` of the endpoint,
    /// `name` is the display name.
    private static let nameParameter = "name"

    /// The parameter of `schedule agent` that holds the id of the agent.
    private static let agentParameter = "agent"

    /// The one name of the agent that only `schedule agent` takes.
    static let workerName = "worker"

    /// The other names of the verbs that run work, for the two nouns.
    private static let sharedVerbs: [String: [String]] = [
        "start": ["run"],
        "cancel": ["stop"],
    ]

    /// The table of the noun `agent`.
    ///
    /// The `id` takes the names of other agent tools too, for example
    /// `subagentType`. `name` is an alias of `id` only where no display name
    /// is: in `Query.agent` and `Mutation.removeAgent`.
    static let agent: NounAliasTable = {
        var table = NounAliasTable.makeCatalog(singular: "agent", plural: "agents")
        table.addVerbs(sharedVerbs)
        table.addVerbs(["check": ["status"]])
        let catalogNames = table.parameters[idParameter, default: []].filter { $0 != nameParameter }
        table.parameters[idParameter] = ["agent"] + catalogNames + ["agentType", "subagent", "subagentType"]
        table.rootFields["Query", default: [:]]["agents", default: []].append("findAgents")
        table.rootFields["Query", default: [:]]["agent", default: []].append("findAgent")
        for coordinate in ["Query.agent", "Mutation.removeAgent"] {
            table.arguments[coordinate, default: [:]][idParameter, default: []].append(nameParameter)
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
    /// `show` gives `list`, because the tool has no `show schedule`. The
    /// resolver reads the verbs of each table for each noun, but an operation
    /// with the verb as given comes first. Thus `show agent` is the operation
    /// `show agent`.
    static let schedule: NounAliasTable = {
        var table = NounAliasTable.makeCatalog(singular: "schedule", plural: "schedules")
        table.addVerbs(sharedVerbs)
        table.addVerbs(["list": ["show"]])
        let scheduleNames = ["scheduleID", "scheduleId", "taskID", "taskId", "schedule", "task", "jobID", "jobId"]
        let catalogNames = table.parameters[idParameter, default: []].filter { !scheduleNames.contains($0) }
        table.parameters[idParameter] = scheduleNames + catalogNames
        table.rootFields["Query"]?["diagnostics"] = nil
        table.rootFields["Query"]?["cursor"] = nil
        table.rootFields["Query"]?["scheduleCursor"] = []
        table.rootFields["Subscription"] = ["scheduleChanges": ["schedulesChanges"]]
        table.arguments = ["Subscription.scheduleChanges": ["after": ["since"]]]
        return table
    }()

    /// Each name that a call of the tool can give the id of an agent in:
    /// `name`, and the aliases of the `id` of ``agent``.
    static let agentNames = [nameParameter] + agent.parameters[idParameter, default: []]

    /// The tables that the endpoint reads.
    static let endpointNouns = [agent, schedule]

    /// The tables that the resolver of the tool reads: ``agent`` with the
    /// parameter names of the tool, and ``schedule``.
    ///
    /// The tool gives the id of an agent in `name`, and in `agent` for
    /// `schedule agent`. Thus the aliases of the `id` go to these two
    /// parameters. The `id` of `check agent`, `cancel agent` and `send agent`
    /// is the id of a run, not of an agent. It gets no alias, thus the name of
    /// an agent is never read as a run. The `id` of `show agent` is the id of
    /// an agent, and ``ShowAgent`` declares its aliases.
    static let toolNouns: [NounAliasTable] = {
        var table = agent
        table.parameters[idParameter] = nil
        table.parameters[nameParameter] = agentNames.filter { $0 != nameParameter }
        table.parameters[agentParameter] = agentNames.filter { $0 != agentParameter } + [workerName]
        return [table, schedule]
    }()
}

extension NounAliasTable {
    /// Adds verb aliases after the aliases that each verb has.
    ///
    /// - Parameter aliases: The aliases to add, by the canonical verb.
    fileprivate mutating func addVerbs(_ aliases: [String: [String]]) {
        verbs.merge(aliases) { existing, added in existing + added }
    }
}
