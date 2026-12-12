import FoundationModelsExtras
import Graphiti
import GraphQL

// The GraphQL schema of the `agents` endpoint (AG-8): the context, the
// resolver, and the Graphiti API over one `AgentRegistry`. The types that the
// resolvers give are in `AgentsGraphTypes.swift`.

// MARK: - Resolver and context

/// The context of one call of the `agents` endpoint: the cursor and the
/// catalog that each field of the call reads.
///
/// The call reads the cursor of the change log first, then the catalog. The
/// change log takes the change of a build only after the build swapped its
/// catalog in, thus each change up to the cursor is in the catalog.
///
/// A client does not rely on this order inside one call. It uses the order of
/// the catalog contract: it queries `cursor`, then `agents` in a second
/// request, then it subscribes to `changes(after:)` with that cursor. A change
/// can come that the state already has, thus the client reads the object of
/// each change again.
struct AgentsGraphContext: GraphQLRunContext {
    /// The warnings of the call.
    let warnings = ResponseWarnings()

    /// The cursor of the newest change when the call started.
    let cursor: String

    /// The catalog of the call, or `nil` before the first load of the
    /// registry.
    private let catalog: AgentCatalog?

    /// The current build of the registry.
    let build: AgentRegistry.CurrentBuild

    /// Reads the cursor, then the catalog of the current build of a
    /// registry.
    ///
    /// - Parameter build: The current build of the registry.
    init(reading build: AgentRegistry.CurrentBuild) async {
        cursor = await build.changeLog.cursor
        catalog = build.loadedCatalog()
        self.build = build
    }

    /// Gives the catalog of the call.
    ///
    /// - Returns: The catalog. The call does no I/O.
    /// - Throws: ``AgentsGraphError/catalogNotLoaded`` before the first load
    ///   of the registry: its empty catalog does not tell that the folder has
    ///   no agent.
    func loadedCatalog() throws -> AgentCatalog {
        guard let catalog else {
            throw AgentsGraphError.catalogNotLoaded
        }
        return catalog
    }
}

/// The root resolver of the `agents` endpoint over the catalog and the
/// change log of one registry.
///
/// The registry is the port of the catalog (EXTRAS-9 rule 1): the
/// `list agents` operation of the `agents` tool reads the same `catalog()`.
/// Each query field reads the catalog of its call, ``AgentsGraphContext``,
/// thus each field of one call reads one build. The resolver holds the
/// change log of the registry, the runners over the registry, and a weak
/// reference to the registry for the writes and the reload of a mutation.
/// The runners also do the work of the run fields.
struct AgentsGraphResolver: Sendable {
    /// The change log of the registry of the catalog of the session folder.
    let changeLog: ChangeLog<ChangedIDs>

    /// The runners over the registry. `searchAgents` reads the agent search
    /// of the first runner. The run fields start, find and cancel the runs
    /// of the runners.
    let directory: AgentRunnerDirectory

    /// The registry that a mutation writes and reloads.
    let registryReference: AgentsGraphRegistryReference

    /// Resolves `Query.cursor`.
    ///
    /// `AgentRegistry.onReload` publishes a catalog before the change log has
    /// its change. Thus a call that a reader of `onReload` makes at once for
    /// a catalog can give the cursor before the change of that catalog, and
    /// `changes(after:)` with that cursor gives the change again: a change
    /// comes two times, never zero times.
    ///
    /// - Parameter context: The context of the call.
    /// - Returns: The cursor of the newest change of the catalog that the
    ///   call reads.
    func cursor(context: AgentsGraphContext, arguments _: NoArguments) -> String {
        context.cursor
    }

    /// Resolves the source stream of `Subscription.changes`.
    ///
    /// - Parameter arguments: The cursor to resume after.
    /// - Returns: The changes after the cursor, or only the changes after the
    ///   start of the subscription when there is no cursor. The stream ends
    ///   with `RESYNC_REQUIRED` when the log cannot resume after the cursor.
    func changes(
        context _: AgentsGraphContext, arguments: AgentsGraphChangesArguments
    ) async -> ChangeLog<ChangedIDs>.Changes {
        await changeLog.changes(after: arguments.after)
    }

    /// Resolves `Query.agents`: one page of the agents of the catalog
    /// (``AgentsPaging``), the page of `list agents` of the tool.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The size and the cursor of the page, and the filter.
    /// - Returns: The page, sorted by id. With a filter, only the agents that
    ///   pass it, as in `list agents`. A filter with `is:trashed` gives the
    ///   agent copies in the Trash, newest first.
    /// - Throws: ``AgentsGraphError/catalogNotLoaded`` before the first load
    ///   of the registry. `SearchQueryError` (`INVALID_QUERY`) for a filter
    ///   that does not parse. `PageError` for a `first` below one or an
    ///   `after` that is not a cursor of the list.
    func agents(
        context: AgentsGraphContext, arguments: AgentsGraphAgentsArguments
    ) throws -> AgentsGraphPage<AgentsGraphAgent> {
        let catalog = try context.loadedCatalog()
        let request = try PageRequest(size: arguments.first, cursor: arguments.after)
        let live = catalog.definitions.map { AgentSearchEntry($0, in: catalog) }
        let page = try AgentsPaging.agentsPage(of: live + trashEntries(), filter: arguments.filter, request: request)
        let writer = registryReference.registry.map(AgentWriter.init(registry:))
        return AgentsGraphPage(page) { entry in Self.agent(of: entry, in: catalog, writer: writer) }
    }

    /// Resolves `Query.agent`.
    ///
    /// The id is the id that `start agent` accepts: the canonical id of the
    /// agent, ``AgentDefinition/id``.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The id of the agent.
    /// - Returns: The agent, or `nil` when no agent of the catalog has the id.
    /// - Throws: ``AgentsGraphError/catalogNotLoaded`` before the first load
    ///   of the registry.
    func agent(context: AgentsGraphContext, arguments: AgentsGraphAgentArguments) throws -> AgentsGraphAgent? {
        let catalog = try context.loadedCatalog()
        return catalog.definition(named: arguments.id.text).map { definition in
            AgentsGraphAgent(definition, in: catalog)
        }
    }

    /// Resolves `Query.diagnostics`.
    ///
    /// - Parameter context: The context of the call.
    /// - Returns: Each diagnostic of the catalog, in the order of the catalog:
    ///   also each diagnostic of a file that gave no agent.
    /// - Throws: ``AgentsGraphError/catalogNotLoaded`` before the first load
    ///   of the registry.
    func diagnostics(context: AgentsGraphContext, arguments _: NoArguments) throws -> [CatalogDiagnostic] {
        try context.loadedCatalog().diagnostics.map(CatalogDiagnostic.init(_:))
    }
}

// MARK: - The API

/// The Graphiti engine of the `agents` endpoint.
struct AgentsGraphAPI: API {
    /// The type of a component of the schema.
    typealias SchemaType = TypeComponent<AgentsGraphResolver, AgentsGraphContext>

    /// The type of a root field of the schema: a query or a subscription.
    typealias QueryField = FieldComponent<AgentsGraphResolver, AgentsGraphContext>

    /// The name of the subscription of the changes of the catalog.
    static let changesFieldName = "changes"

    /// The name of the subscription of the changes of the runs.
    static let runChangesFieldName = "runChanges"

    /// The name of the query of the cursor of the changes of the runs.
    static let runCursorFieldName = "runCursor"

    /// The argument of a change subscription that holds the cursor to resume
    /// after.
    static let cursorArgumentName = "after"

    /// The text of the description of a `diagnostics` field of an agent.
    private static let diagnosticsDescription =
        "Each finding of the load of the catalog that names this agent, for example a missing description."

    /// The root resolver.
    let resolver: AgentsGraphResolver

    /// The schema.
    let schema: Schema<AgentsGraphResolver, AgentsGraphContext>

    /// Builds the schema over the change log of a registry.
    ///
    /// `addDiagnostics(at:)` of the toolkit gives the shared `Diagnostic`
    /// type, its `DiagnosticSeverity` enum, and the `Query.diagnostics` field.
    /// `addLayer(of:names:)` gives `AgentLayer` and `AgentLayerName`.
    ///
    /// - Parameters:
    ///   - changeLog: The change log of the registry of the catalog.
    ///   - runners: The runners over the registry.
    ///   - registryReference: The registry that a mutation writes.
    /// - Throws: An error of the schema builder.
    init(
        changeLog: ChangeLog<ChangedIDs>, runners: AgentRunnerDirectory,
        registryReference: AgentsGraphRegistryReference
    ) throws {
        resolver = AgentsGraphResolver(
            changeLog: changeLog, directory: runners, registryReference: registryReference)
        schema = try Self.makeSchema()
    }

    /// Builds the schema of the endpoint. It needs no registry and no store:
    /// the live endpoint and the schema-only group (``AgentsGraph/schemaOnlyGroup()``)
    /// both use it, thus they give the same SDL.
    ///
    /// - Returns: The schema.
    /// - Throws: An error of the schema builder.
    static func makeSchema() throws -> Schema<AgentsGraphResolver, AgentsGraphContext> {
        try sharedSchema.get()
    }

    /// The schema, built once per process. A built schema is never freed, so each
    /// instance of the endpoint shares this one; the per-call values travel in the context.
    private static let sharedSchema = Result { try buildSchema() }

    /// Builds the schema. Only ``sharedSchema`` calls it.
    private static func buildSchema() throws -> Schema<AgentsGraphResolver, AgentsGraphContext> {
        try SchemaBuilder(AgentsGraphResolver.self, AgentsGraphContext.self)
            .addToolkitScalars()
            .addToolkitIDScalar()
            .addUnifiedSearchTypes()
            .addLayer(of: AgentsAliases.agent, names: CatalogLayer.Name.ofAgents)
            .add {
                Self.marketplaceType()
                Self.agentType()
                AgentsGraphPage<AgentsGraphAgent>.type(itemType: "Agent")
                Self.conflictType()
                Self.searchItemType()
                AgentsGraphSearchPage<AgentsGraphSearchItem>.type(as: "AgentSearchPage", noun: AgentsAliases.agent)
                Self.changeType()
                Self.addInput()
                Self.updateInput()
                Self.emptyTrashPayloadType()
                Self.trashInput()
                Self.restoreInput()
                Self.emptyTrashInput()
            }
            .addQuery {
                Self.cursorField()
                Self.agentsField()
                Self.agentField()
                Self.searchAgentsField()
            }
            .addDiagnostics(at: AgentsGraphResolver.diagnostics)
            .add {
                Self.runStateEnum()
                Self.runType()
                AgentsGraphPage<AgentsGraphRun>.type(itemType: "AgentRun")
                Self.startAgentInput()
                Self.sendAgentInput()
                Self.cancelAgentInput()
            }
            .addQuery {
                Self.agentRunField()
                Self.agentRunsField()
                Self.runCursorField()
            }
            .addMutation {
                Self.addAgentField()
                Self.updateAgentField()
                Self.trashAgentField()
                Self.restoreAgentField()
                Self.emptyTrashField()
                Self.startAgentField()
                Self.sendAgentField()
                Self.cancelAgentField()
            }
            .addSubscription {
                Self.changesField()
                Self.runChangesField()
            }
            .build()
    }

    // MARK: Object types

    /// The `AgentMarketplace` type.
    ///
    /// - Returns: The type.
    private static func marketplaceType() -> SchemaType {
        Type(AgentsGraphMarketplace.self, as: "AgentMarketplace") {
            Field("id", at: \.id).description("The display id of the marketplace.")
            Field("sha", at: \.sha).description("The commit of the snapshot, or null before the first install.")
        }
        .description("The marketplace that gave an agent. The URL of its source is never given.")
    }

    /// The `Agent` type.
    ///
    /// - Returns: The type.
    private static func agentType() -> SchemaType {
        Type(AgentsGraphAgent.self, as: "Agent") {
            Field("id", at: \.id).description("The id of the agent: the name of its folder.")
            Field("name", at: \.name)
                .description(
                    "The name to show: the name key, for example Default for the default agent. The id when the key is absent."
                )
            Field("path", at: \.path)
                .description(
                    "The absolute path of the AGENT.md of the agent, in the layer that gave it: "
                        + "<root>/<id>/AGENT.md, <root>/agents/<id>/AGENT.md, or <root>/AGENT.md for the default agent.")
            Field("description", at: \.description)
                .description("The description key: when to use the agent. Null when the key is absent.")
            Field("model", at: \.model).description("The model key, or null when the key is absent or empty.")
            Field("color", at: \.color).description("The color key, or null when the key is absent.")
            Field("background", at: \.background).description("The background key, or null when the key is absent.")
            Field("body", at: \.body).description("The Markdown body of the AGENT.md, not rendered.")
            Field("enabled", at: \.enabled)
                .description("True when the agent is on. An agent that is off cannot start.")
            Field("isModelVisible", at: \.isModelVisible)
                .description(
                    "True when the model can see and start the agent: it is on, it has a description, and "
                        + "disable-model-invocation is not true.")
            Field("isUserInvocable", at: \.isUserInvocable)
                .description("True when the agent is a slash command: it is on, and user-invocable is not false.")
            Field("isDefault", at: \.isDefault)
                .description("True for the default agent, the root AGENT.md of a layer, with the id default.")
            Field("layer", at: \.layer).description("The layer that gave the agent.")
            Field("marketplace", at: \.marketplace)
                .description("The marketplace that gave the agent, or null for a local layer.")
            Field("marketplaceId", at: \.marketplaceId)
                .description("The id of the marketplace that gave the agent, or null for a local layer.")
            Field("diagnostics", at: \.diagnostics).description(diagnosticsDescription)
            Field("conflicts", at: \.conflicts)
                .description(
                    "Each unresolved conflict version of the file of the agent, for example a synced version "
                        + "from a different device. Empty when the file has no conflict.")
            Field("tags", at: \.tags)
                .description(
                    "The tags of the agent: the tags key of its AGENT.md, then the tags of its entry in the facts "
                        + "file of the user layer, each tag once. For a copy in the Trash, the tags of its file "
                        + "in the Trash.")
            Field("trashID", at: \.trashID)
                .description("The trash id of a copy in the Trash, for restoreAgent. Null for a live agent.")
            Field("trashedAt", at: \.trashedAt)
                .description("The time of the trash of a copy in the Trash, in ISO 8601 and UTC. Null for a live agent.")
            Field("uncovered", at: \.uncovered)
                .description(
                    "For a copy in the Trash: the live agent of the same id that the trash uncovered in a lower "
                        + "layer. Null when no such agent applies, and for a live agent.")
        }
        .description("One agent of the catalog of the session folder.")
    }

    /// The `AgentConflict` type.
    ///
    /// - Returns: The type.
    private static func conflictType() -> SchemaType {
        Type(AgentsGraphConflict.self, as: "AgentConflict") {
            Field("id", at: \.id)
                .description("The id of the version. The host finds the version again with this id.")
            Field("deviceName", at: \.deviceName)
                .description("The name of the device that saved the version, or null when it is not known.")
            Field("modifiedAt", at: \.modifiedAt)
                .description("The time of the last change of the version, or null when it is not known.")
        }
        .description(
            "One unresolved conflict version of the file of an agent. A change of the conflicts of an agent "
                + "puts its id in changed of AgentChange.")
    }

    /// The `AgentChange` type: the shared change shape of the toolkit,
    /// ``IDChange``, under the name that EXTRAS-9 rule 9 gives it for the
    /// noun `Agent`.
    ///
    /// - Returns: The type.
    private static func changeType() -> SchemaType {
        Type(IDChange.self, as: "AgentChange") {
            Field("cursor", at: \.cursor).description("The cursor that resumes after this change.")
            Field("at", at: \.at).description("The time of the reload that made the change.")
            Field("added", at: \.added)
                .description("The ids of the agents that the reload added. Query agent(id:) for each.")
            Field("changed", at: \.changed)
                .description(
                    "The ids of the agents whose file or diagnostics the reload changed. Query agent(id:) for each.")
            Field("removed", at: \.removed)
                .description("The ids of the agents that the reload removed. A removed agent needs no query.")
        }
        .description("One reload of the catalog of the session folder that added, changed or removed an agent.")
    }

    // MARK: Query fields

    /// The `Query.cursor` field.
    ///
    /// - Returns: The field.
    private static func cursorField() -> QueryField {
        Field("cursor", at: AgentsGraphResolver.cursor)
            .description(GraphQLChangeFeedText.cursor)
    }

    /// The `Query.agents` field.
    ///
    /// - Returns: The field.
    private static func agentsField() -> QueryField {
        Field("agents", at: AgentsGraphResolver.agents) {
            Argument(GraphQLPage.firstArgument, at: \.first).defaultValue(ListPaging.defaultSize)
                .description(ListPaging.firstText)
            Argument(GraphQLPage.afterArgument, at: \.after).description(ListPaging.afterText)
            Argument("filter", at: \.filter).description(AgentsToolGuides.filter)
        }
        .description(
            "One page of the agents of the catalog of the session folder, sorted by id. With a filter, only the "
                + "agents that pass it. Gives INVALID_QUERY for a filter that does not parse.")
    }

    /// The `Query.agent(id:)` field.
    ///
    /// - Returns: The field.
    private static func agentField() -> QueryField {
        Field("agent", at: AgentsGraphResolver.agent) {
            Argument("id", at: \.id).description("The id of the agent.")
        }
        .description("One agent of the catalog, or null when no agent has the id.")
    }

    // MARK: Subscription fields

    /// The `Subscription.changes(after:)` field: one ``IDChange`` for each
    /// entry of the change log.
    ///
    /// - Returns: The field.
    private static func changesField() -> QueryField {
        SubscriptionField(
            changesFieldName,
            at: { (entry: ChangeLogEntry<ChangedIDs>) in
                { (_: AgentsGraphContext, _: AgentsGraphChangesArguments) async throws -> IDChange in
                    IDChange(entry)
                }
            },
            atSub: AgentsGraphResolver.changes
        ) {
            Argument(cursorArgumentName, at: \.after)
                .description("The cursor to resume after, from cursor or a change. Omit it for the new changes only.")
        }
        .description(
            "One change for each reload that adds, changes or removes an agent. "
                + "A change can come that you already have: query the agent again. "
                + "A cursor that cannot resume gives RESYNC_REQUIRED.")
    }
}
