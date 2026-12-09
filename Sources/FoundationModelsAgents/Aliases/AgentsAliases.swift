import FoundationModelsExtras

/// The alias table of the noun `agent` (D250, EXTRAS-13).
///
/// This is the one place of the names. The resolver of the `agents` tool
/// reads ``toolNouns``. The `agents` endpoint reads no alias: a document is
/// strict, and a wrong name fails with a correction
/// (``AgentsGraph/nameHints``). The table starts from the catalog contract
/// (`NounAliasTable.makeCatalog(singular:plural:)`, D251) and adds only the
/// names that the contract does not have. The noun `schedule` has its own
/// table, ``SchedulesAliases``, for the `schedules` tool and endpoint.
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
    /// on their `id`.
    static let idNamesWithNoDisplayName = [nameParameter]

    /// The first alias of the `id` of an agent: `agent`.
    private static let agentParameter = "agent"

    /// The names of the id of an agent in other agent tools, for example
    /// `subagentType`. They are aliases of the `id` of ``agent``, and they name
    /// only an agent, never a run (``agentOnlyNames``).
    private static let otherToolIDNames = ["agentType", "subagent", "subagentType"]

    /// The other names of `show` that the catalog contract does not have:
    /// `read` and `fetch`. The `schedules` tool has them too
    /// (``SchedulesAliases/schedule``). `run` is not an alias of `start` in a
    /// table: the shared verb family of Extras (`VerbFamilies`) gives `run`
    /// to `start` of each noun, and the group check refuses a table that
    /// repeats a family.
    static let showVerbs: [String: [String]] = [
        "show": ["read", "fetch"]
    ]

    /// The other names that the catalog contract does not have:
    /// ``showVerbs``, `stop` for `cancel`, the verb that stops a run, and
    /// `status` for `check`, the verb that reads a run.
    private static let agentVerbs = showVerbs.merging(["cancel": ["stop"], "check": ["status"]]) { $1 }

    /// The table of the noun `agent`.
    ///
    /// The `id` takes the names of other agent tools too, for example
    /// `subagentType`. `name` is not in the table: it is the display name of
    /// `add agent` and `edit agent`. The operations whose `id` has no display
    /// name declare it (``idNamesWithNoDisplayName``).
    ///
    /// The noun has the Trash (`trash: true`): the table of Extras gives
    /// `trash` (aliases `remove`, `delete`, `rm`, `del`), `restore` (aliases
    /// `untrash`, `putBack`), `empty trash`, and their root fields.
    static let agent: NounAliasTable = {
        var table = NounAliasTable.makeCatalog(singular: "agent", plural: "agents", trash: true)
            .adding(verbs: agentVerbs)
        let catalogNames = table.parameters[idParameter, default: []].filter { $0 != nameParameter }
        table.parameters[idParameter] = [agentParameter] + catalogNames + otherToolIDNames
        return table
    }()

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

    /// Each key of the `id` of `add agent` and `edit agent`: `id` and its
    /// aliases. `name` is not one of them.
    static let idKeys = [idParameter] + agentIDAliases

    /// The names of an agent that name only an agent, never a run.
    static let agentOnlyNames = ["agentName"] + otherToolIDNames

    /// The aliases of the id of a run: the aliases of the `id` of ``agent``
    /// but ``agentOnlyNames``, thus `agent`, `agentId` and `agentID`. This is
    /// the one table of the names of a run id. The `id` of `check agent`,
    /// `cancel agent` and `send agent` of the tool (``toolNouns``) reads it.
    static let runIDNames = agent.parameters[idParameter, default: []].filter { name in
        !agentOnlyNames.contains(name)
    }

    /// The canonical verbs of the operations on an agent whose `id` is the id
    /// of the agent.
    static let agentIDVerbs = ["show", "add", "edit", "trash", "restore", "enable", "disable", "tag", "untag"]

    /// The tables that the resolver of the tool reads: ``agent`` with the
    /// names of an agent that are not the name of a run.
    ///
    /// `start agent` takes the id in `name`, and declares ``agentIDAliases``
    /// on the operation (``StartAgent``). They are not in the table: `name` of
    /// `add agent` and `edit agent` is the display name, and an alias of the
    /// `id` must not fill it.
    ///
    /// The id of `check agent`, `cancel agent` and `send agent` is the id of a
    /// run. Thus the names of an agent that are not also the name of a run
    /// (``agentOnlyNames``) are aliases of the `id` only for the verbs whose
    /// `id` is an agent (``agentIDVerbs``), in `operationParameters`. `agent`,
    /// `agentId` and `agentID` stay aliases of the `id` of each verb.
    static let toolNouns: [NounAliasTable] = {
        var table = agent
        table.parameters[idParameter] = runIDNames
        for verb in agentIDVerbs {
            table.operationParameters[verb, default: [:]][idParameter, default: []].append(contentsOf: agentOnlyNames)
        }
        return [table]
    }()
}
