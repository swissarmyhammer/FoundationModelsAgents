import FoundationModelsExtras
import GraphQL

/// The `agents` GraphQL endpoint (AG-8, EXTRAS-9): the agent catalog of the
/// session folder for the clients of the agent, over one ``AgentRegistry``.
///
/// The endpoint has the scope of the session folder: the host keeps one
/// registry for each session folder, whose project layer is that folder
/// (AG-10). Thus the catalog of a call is the catalog that the session of the
/// call sees. The registry is the one port of the catalog (EXTRAS-9 rule 1):
/// the `list agents` operation of the `agents` tool reads the same
/// `catalog()` (``AgentsToolContext``).
///
/// - `Query.agents` gives each agent of the catalog, sorted by id.
/// - `Query.agent(id:)` gives one agent, or `null` for an id that no agent
///   has. The id is the id that `start agent` takes. The `show agent`
///   operation of the `agents` tool reads the same agent.
/// - `Query.diagnostics` gives each finding of the load, also of a file that
///   gave no agent, and `Agent.diagnostics` gives the findings of one agent.
///   Each is the shared `Diagnostic` type of the catalog contract (D251): an
///   `UPPER_SNAKE` `code` (``AgentDiagnostic/Code``), a `severity`, the `id`
///   of the agent or `null`, the `path` of the file, and a `message`. The
///   severity is `ERROR` for an agent that does not load
///   (``AgentDiagnostic/Severity/skip``), `WARNING` or `ADVISORY`. The `list diagnostics` operation of the `agents` tool
///   gives the same findings.
/// - `Agent.conflicts` gives each unresolved conflict version of the file of
///   one agent, for example a sync service version from a different device
///   (``AgentConflictVersionSource``). A new version or a resolve puts the id
///   of the agent in `changed` of an `AgentChange`.
/// - `Query.searchAgents(query:first:after:)` gives one page of the search of
///   the metadata registry, over each agent of the catalog. A query that does
///   not parse gives `INVALID_QUERY`, a wrong cursor gives `INVALID_CURSOR`,
///   and a `first` below one gives `INVALID_AGENT`.
/// - `Query.cursor` and `Subscription.changes(after:)` give the changes of
///   the catalog (EXTRAS-9 rule 9): one `AgentChange` for each reload that
///   adds, changes or removes an agent, with the ids in `added`, `changed`
///   and `removed`. A client queries `agent(id:)` again for each added or
///   changed id. A cursor that the change log cannot resume after gives
///   `RESYNC_REQUIRED`. `AgentRegistry.onReload`
///   publishes a catalog before the change log has its change, thus a
///   `cursor` that a reader of `onReload` reads at once can come before that
///   change: the change then comes again after the cursor, and no change is
///   lost.
///
/// - `Mutation.addAgent`, `Mutation.updateAgent`, `Mutation.trashAgent`,
///   `Mutation.restoreAgent` and `Mutation.emptyTrash` add, edit, move to the
///   Trash, put back and delete for good an agent in the user layer or the
///   project layer (D190). Each write goes to `AgentWriter`, the writer of the
///   `add agent`, `edit agent`, `trash agent`, `restore agent` and
///   `empty trash` operations of the `agents` tool, and then
///   the registry reloads, thus `changes` gives one `AgentChange` for it.
///   `updateAgent` writes only the fields that the input gives, and each
///   other key of the frontmatter stays. Its `enabled` turns an agent on or
///   off, as `enable agent` and `disable agent` of the tool do. An update
///   that changes nothing writes no file and gives no change. A mutation that would give the file
///   a new finding of the severity `WARNING` or `ERROR` gives `INVALID_AGENT`
///   and writes nothing. The agent (no viewer) and each client can write.
///   The other errors are `NOT_FOUND`, `AGENT_EXISTS` and `AGENT_READ_ONLY`.
///
/// - `Mutation.startAgent`, `Mutation.sendAgent` and `Mutation.cancelAgent`
///   start a run, send a message to a run and cancel a run, with the checks
///   of `start agent`, `send agent` and `cancel agent` of the `agents` tool.
///   `Query.agentRun(id:)` and `Query.agentRuns` give the state of the runs,
///   as `check agent` does, and they do not change the memory of the last
///   check of the tool. `startAgent` never waits: a run whose setup failed
///   is a `FAILED` run. A model that calls through its GraphQL tool
///   (`ToolContext.current`) starts a run with its session as the caller, and
///   sees only the runs of its session. Each other client, or the host,
///   starts a host-driven run with no caller, and sees each run of each
///   runner. The first runner of the registry starts each run, and a lookup
///   reads each runner. With no runner, or after ``AgentRunner/stop()``, a
///   work mutation gives ``AgentsGraphError/runnerNotAvailable``.
///   `send caller` has no field: only a run has a caller.
///
/// A document is strict: the endpoint rewrites no name. A wrong field,
/// argument or `input` field fails validation with
/// `GRAPHQL_VALIDATION_FAILED`, and `extensions.correction` names the nearest
/// real names and the real name of a name hint (``nameHints``).
///
/// Before the first `load()` of the registry, each query field of the
/// catalog and each mutation gives ``AgentsGraphError/catalogNotLoaded``. The
/// queries of the runs do not read the catalog.
///
/// The schedules are not in this endpoint: the `schedules` endpoint
/// (``SchedulesGraph``) has them. They moved to a different endpoint, thus a
/// name of the old schedule fields is not here: `schedules`,
/// `schedule`, `scheduleCursor`, `scheduleChanges`, `addSchedule`,
/// `updateSchedule` and `removeSchedule` give `GRAPHQL_VALIDATION_FAILED`,
/// the error of an unknown field.
///
/// The endpoint is a reference type: the registry makes one endpoint, and
/// each ``AgentsTool`` over the registry gives that same instance in its
/// `graphQLEndpoints` (EXTRAS-9 rule 1). A host finds it with
/// `tool as? any GraphQLEndpointTool`, or with no tool through
/// ``AgentRegistry/agentsGraph()``. The endpoint reads the catalog and the
/// one change log of the registry. It keeps only a weak reference to the
/// registry, for the writes of a mutation.
public final class AgentsGraph: GraphQLEndpoint {
    /// The name of the endpoint.
    public static let endpointName = "agents"

    /// The name hints of the endpoint, for the correction of a wrong name
    /// (`GraphQLNameCorrection` of Extras). A hint gives the real name of a
    /// wrong name that is too far by spelling for the nearest search. It only
    /// adds text to `extensions.correction`: the wrong name still fails.
    ///
    /// The hints are the names that the endpoint rewrote before: the verbs
    /// `get`, `list`, `all`, `find`, `create`, `edit`, `remove`, `delete`,
    /// `run` and `stop`, `name` and `agent` for the `id` of an agent, `since`
    /// for `after`, and the names of the tool for `content`, `layer` and
    /// `path` (``inputHints``).
    static let nameHints: [String: String] = inputHints.merging([
        "Query.getAgent": "agent",
        "Query.listAgents": "agents",
        "Query.allAgents": "agents",
        "Query.findAgents": "searchAgents",
        "Query.listDiagnostics": "diagnostics",
        "Query.agent.name": AgentsAliases.idParameter,
        "Query.agent.agent": AgentsAliases.idParameter,
        "Query.agentRun.agent": AgentsAliases.idParameter,
        "Diagnostic.agent": AgentsAliases.idParameter,
        "Subscription.changes.since": "after",
        "Mutation.createAgent": "addAgent",
        "Mutation.editAgent": "updateAgent",
        "Mutation.removeAgent": "trashAgent",
        "Mutation.deleteAgent": "trashAgent",
        "Mutation.runAgent": "startAgent",
        "Mutation.stopAgent": "cancelAgent"
    ]) { input, _ in input }

    /// The hints of the `input` fields: the names that the tool takes for
    /// `content` (`text`), for `layer` (`source` and `target`) and for `path`
    /// (`document` and `file`).
    static let inputHints: [String: String] = [
        "AddAgentInput.text": "content",
        "AddAgentInput.source": "layer",
        "AddAgentInput.target": "layer",
        "UpdateAgentInput.text": "content",
        "UpdateAgentInput.source": "layer",
        "UpdateAgentInput.target": "layer",
        "UpdateAgentInput.document": "path",
        "UpdateAgentInput.file": "path"
    ]

    /// The name of the endpoint.
    public let name = endpointName

    /// The version of the schema, for the live endpoint and the schema-only
    /// group.
    static let schemaVersion = "4"

    /// The version of the schema.
    public let version = schemaVersion

    /// The scope of the endpoint: the session folder.
    static let endpointScope = GraphQLEndpointScope.sessionFolder

    /// The scope of the endpoint: the session folder.
    public let scope = endpointScope

    /// The marks of the root fields: the operations of the `agents` tool that
    /// do the work of each one (``derivedFieldMarks(sdl:)``), thus each mark
    /// has the facts that its operations declare.
    ///
    /// `updateAgent` has `edit`, `enable`, `disable`, `tag` and
    /// `untag agent`, each with the fact `change`. `startAgent` and
    /// `sendAgent` have `delegate`, `emptyTrash` has `delete`, and
    /// `agentRun` and `agentRuns` have `check agent` (`read`). The feed
    /// `changes` and the `cursor` read and run no operation, and have a mark
    /// with no operation.
    public let fieldMarks: GraphQLFieldMarks

    /// The schema of the gate of each direct call, built one time at init
    /// from the SDL of the endpoint (Extras `GraphQLGateSchema`).
    let gateSchema: GraphQLGateSchema

    /// The current build of the registry: the catalog and the change log
    /// that each call reads.
    private let build: AgentRegistry.CurrentBuild

    /// The Graphiti engine of the endpoint.
    private let api: AgentsGraphAPI

    /// Makes an endpoint over a registry.
    ///
    /// The endpoint reads the same catalog and the same change log as the
    /// endpoint that the `agents` tool gives, thus it gives the same cursor
    /// and the same changes. It is a new instance with a schema of its own: a
    /// host reads the one endpoint of the registry,
    /// ``AgentRegistry/agentsGraph()``, instead.
    ///
    /// - Parameter registry: The registry of the catalog of the session
    ///   folder. The host loads it. A query reads no file; a mutation writes
    ///   the files of an agent and reloads the registry. The endpoint keeps
    ///   only a weak reference to the registry, thus the host keeps the
    ///   registry while it sends mutations: a mutation after the release
    ///   gives `INTERNAL`.
    /// - Throws: An error of the schema builder.
    public convenience init(registry: AgentRegistry) throws {
        try self.init(build: registry.currentBuild, registry: registry)
    }

    /// Makes an endpoint over the current build of a registry.
    ///
    /// ``AgentsGraphPort`` uses this init. The endpoint keeps a weak
    /// reference to the registry, thus the registry still owns its endpoint
    /// with no reference cycle.
    ///
    /// - Parameters:
    ///   - build: The current build of the registry of the catalog.
    ///   - registry: The registry that a mutation writes and reloads.
    /// - Throws: An error of the schema builder.
    init(build: AgentRegistry.CurrentBuild, registry: AgentRegistry) throws {
        self.build = build
        api = try AgentsGraphAPI(
            changeLog: build.changeLog, runners: registry.runners,
            registryReference: AgentsGraphRegistryReference(registry))
        fieldMarks = Self.derivedFieldMarks(sdl: api.sdl)
        gateSchema = GraphQLGateSchema(schema: api.executableSchema)
    }

    /// The schema of the endpoint in SDL.
    public var schema: String {
        api.sdl
    }

    /// The schema that runs the documents of the endpoint. The gate checks a
    /// call against it, thus a check gets each default that the resolver gets.
    public var executableSchema: GraphQLSchema? {
        api.executableSchema
    }

    /// The name hints of the endpoint: the corrections of a wrong name that
    /// the endpoint gives, the same hints that `respond` and
    /// the gate get.
    public var nameHints: [String: String] {
        Self.nameHints
    }

    /// Runs one GraphQL document.
    ///
    /// Each field of the document reads one catalog and the cursor of its
    /// newest change (`AgentsGraphContext`).
    ///
    /// The gate of Extras runs first, with `refusesUnknownCaller`: a mutation
    /// of a call with no viewer and no `ToolContext` gets `UNKNOWN_CALLER`,
    /// and its resolver does no work. A host that calls this endpoint
    /// directly, outside the composed endpoint, thus gets the same refusal.
    ///
    /// - Parameters:
    ///   - query: The GraphQL document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent.
    ///     The host checks the folder of the call, thus each viewer sees the
    ///     same catalog.
    /// - Returns: The GraphQL response as JSON text.
    /// - Throws: A fault that is not a GraphQL error.
    public func execute(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async throws -> String {
        if let denial = try await CatalogFieldMarks.gateDenial(
            query: query, variables: variables, operationName: operationName, endpoint: self, schema: gateSchema,
            viewer: viewer, nameHints: Self.nameHints)
        {
            return denial
        }
        let context = await AgentsGraphContext(reading: build)
        return try await api.respond(
            to: query, variables: variables, operationName: operationName, nameHints: Self.nameHints,
            formattedWith: .sortedKeys, context: context)
    }

    /// The number of responses that a subscription stored in its stream when
    /// ``subscribe(query:variables:operationName:viewer:)`` returned.
    ///
    /// `changes(after:)` gives one response for each change of the change
    /// log after the cursor, thus the count is the count of the changes after
    /// the cursor
    /// (``AgentsGraphStoredResponses``). With no cursor, and with the cursor
    /// of the newest change, it is 0. A cursor that the log cannot resume
    /// after gives 1: the response with `RESYNC_REQUIRED`. The conformance
    /// check of Extras ends its wait for the first response on this count,
    /// and not on a clock.
    ///
    /// - Parameters:
    ///   - query: The subscription document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document, or `nil`.
    /// - Returns: The count, or `nil` for a document that does not parse or
    ///   is not the subscription `changes`.
    public func storedResponseCount(
        ofSubscription query: String, variables: [String: Map], operationName: String?
    ) async -> Int? {
        let subscription = AgentsGraphStoredResponses(
            query: query, variables: variables, operationName: operationName,
            changeLogs: [AgentsGraphAPI.changesFieldName: build.changeLog])
        return await subscription?.count()
    }

    /// Starts one GraphQL subscription.
    ///
    /// `changes(after:)` gives one response for each change after the cursor.
    /// A cursor that the change log cannot resume after gives one final
    /// response with `RESYNC_REQUIRED`, and the stream then ends.
    ///
    /// - Parameters:
    ///   - query: The subscription document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent.
    /// - Returns: The GraphQL response of each event as JSON text.
    /// - Throws: A fault that is not a GraphQL error.
    public func subscribe(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async throws -> AsyncThrowingStream<String, Error> {
        let context = await AgentsGraphContext(reading: build)
        return try await api.subscribe(
            to: query, variables: variables, operationName: operationName, nameHints: Self.nameHints,
            formattedWith: .sortedKeys, context: context)
    }
}
