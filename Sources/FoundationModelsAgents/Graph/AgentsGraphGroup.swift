import FoundationModelsExtras
import Operations

/// The group `agents` of the unified GraphQL namespace of a host (Extras
/// `docs/SHARED-SURFACES.md`, "The unified namespace", parts 3 to 5).
///
/// Each field of the group delegates to a root field of this endpoint, thus
/// the endpoint, its resolvers and its goldens do not change.
extension AgentsGraph {
    /// The Swift package that gives the groups `agents` and `schedules`.
    static let groupOwner = "FoundationModelsAgents"

    /// The columns of the catalog noun `agent`.
    static let catalogColumns: Set<GraphQLCatalogColumn> = [
        .layer, .enabled, .diagnostics, .content, .path, .search, .tags, .trash
    ]

    /// The fields of the noun that are not standard, each with its verb and
    /// its noun. The group gives each one the verb alone as its name: `start`,
    /// `send` and `cancel` for the work verbs, and `check` for the read of one
    /// run. `agentRuns` and `runCursor` are not a verb and a noun, thus they
    /// keep their package names. `send caller` has no field: only a run has a
    /// caller. The subscription `runChanges` is the extra feed
    /// `agentsRunChanges` of the group.
    static let declaredExtraFields: [GraphQLCatalogGroup.ExtraField] = [
        GraphQLCatalogGroup.ExtraField(
            root: .query, packageField: "agentRun", verb: "check", noun: AgentsAliases.agent.singular),
        GraphQLCatalogGroup.ExtraField(root: .query, packageField: "agentRuns"),
        GraphQLCatalogGroup.ExtraField(root: .query, packageField: AgentsGraphAPI.runCursorFieldName),
        GraphQLCatalogGroup.ExtraField(
            root: .mutation, packageField: "startAgent", verb: "start", noun: AgentsAliases.agent.singular),
        GraphQLCatalogGroup.ExtraField(
            root: .mutation, packageField: "sendAgent", verb: "send", noun: AgentsAliases.agent.singular),
        GraphQLCatalogGroup.ExtraField(
            root: .mutation, packageField: "cancelAgent", verb: "cancel", noun: AgentsAliases.agent.singular)
    ]

    /// The group of this endpoint.
    ///
    /// The standard fields come from the noun table and the columns: `list`,
    /// `show`, `search`, `diagnostics`, `cursor`, `add`, `update`, `trash`,
    /// `restore` and `emptyTrash`. `update(input: { enabled })` turns an
    /// agent on and off. The texts of the group come from the noun table.
    ///
    /// The group gives this endpoint for each session. The endpoint has the
    /// scope of the session folder, thus the host completes the group with
    /// its own map from a session to the endpoint of its folder
    /// (`GraphQLCatalogGroup.with(endpoint:)`).
    public var catalogGroup: GraphQLCatalogGroup {
        Self.catalogGroup(sdl: schema, fieldMarks: fieldMarks) { [self] _ in self }
    }

    /// The group `agents` with its schema and no store, for the one endpoint
    /// that a host composes at its start, before a session exists.
    ///
    /// The group has the same SDL, field marks, fields, feeds and name hints
    /// as ``catalogGroup``: the SDL comes from the same schema builder, and the
    /// marks and the hints from the same static sources. It opens no
    /// registry, starts no task and reads no file. Each call of its endpoint
    /// gets `STORE_NOT_BOUND` (Extras `SchemaOnlyGraphQLEndpoint`): the host
    /// binds the endpoint of a session at the call
    /// (`GraphQLCatalogGroup.with(endpoint:)`).
    ///
    /// - Returns: The group.
    /// - Throws: An error of the schema builder.
    public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup {
        try SchemaOnlyCatalogGroup.make(
            schema: AgentsGraphAPI.makeSchema, name: endpointName, version: schemaVersion, scope: endpointScope,
            nameHints: nameHints, marks: derivedFieldMarks(sdl:),
            catalogGroup: { sdl, marks, endpoint in catalogGroup(sdl: sdl, fieldMarks: marks, endpoint: endpoint) })
    }

    /// The group of the endpoint, with the given SDL, marks and endpoint.
    ///
    /// ``catalogGroup`` and the derivation of ``fieldMarks`` use this one
    /// form of the group.
    ///
    /// - Parameters:
    ///   - sdl: The schema of the endpoint in SDL.
    ///   - fieldMarks: The marks of the root fields.
    ///   - endpoint: Gives the endpoint for the id of a session, or for `nil`.
    /// - Returns: The group.
    static func catalogGroup(
        sdl: String, fieldMarks: GraphQLFieldMarks, endpoint: @escaping @Sendable (String?) -> any GraphQLEndpoint
    ) -> GraphQLCatalogGroup {
        GraphQLCatalogGroup(
            name: endpointName,
            owner: groupOwner,
            noun: AgentsAliases.agent,
            scope: endpointScope,
            sdl: sdl,
            standardFields: GraphQLCatalogGroup.standardFields(of: AgentsAliases.agent, columns: catalogColumns),
            declaredExtraFields: declaredExtraFields,
            feeds: GraphQLCatalogGroup.feeds(ofGroup: endpointName, extraFeeds: [AgentsGraphAPI.runChangesFieldName]),
            fieldMarks: fieldMarks,
            endpoint: endpoint)
    }

    /// The operations of the `agents` tool that do the work of each field of
    /// the group, by the name of the field in the group.
    ///
    /// The map states each field with an operation. `agentRuns` and
    /// `runCursor` are not a verb and a noun, thus only this map gives them
    /// `check agent`, the operation that reads the runs. `update` does the work of `edit`, `enable`,
    /// `disable`, `tag` and `untag agent`.
    static let fieldOperations: [String: [String]] = [
        "list": [ListAgents.opString],
        "show": [ShowAgent.opString],
        "search": [SearchAgents.opString],
        "diagnostics": [ListDiagnostics.opString],
        "add": [AddAgent.opString],
        "update": [
            EditAgent.opString, EnableAgent.opString, DisableAgent.opString, TagAgent.opString,
            UntagAgent.opString
        ],
        "trash": [TrashAgent.opString],
        "restore": [RestoreAgent.opString],
        "emptyTrash": [EmptyTrash.opString],
        "check": [CheckAgent.opString],
        "agentRuns": [CheckAgent.opString],
        AgentsGraphAPI.runCursorFieldName: [CheckAgent.opString],
        "start": [StartAgent.opString],
        "send": [SendAgent.opString],
        "cancel": [CancelAgent.opString]
    ]

    /// Derives the marks of the root fields from the declarations of the
    /// operations of the full `agents` tool (``AgentsTool/operations(of:)``),
    /// with no tool and no runner. The marks read the field view: each
    /// operation whose exposure includes GraphQL. `send caller` is in the
    /// tool only, thus no field has it.
    ///
    /// The group of the derivation has an endpoint that it never calls
    /// (``CatalogFieldMarks/derivationEndpoint``).
    ///
    /// - Parameter sdl: The schema of the endpoint in SDL.
    /// - Returns: The marks.
    static func derivedFieldMarks(sdl: String) -> GraphQLFieldMarks {
        let descriptors = OperationDescriptor.descriptors(
            of: AgentsTool.operations(of: .full), resolver: AgentsTool.operationResolver
        ).filter(\.exposure.includesGraphQL)
        return CatalogFieldMarks.derived(
            group: { endpoint in catalogGroup(sdl: sdl, fieldMarks: .none, endpoint: endpoint) },
            marks: { group in
                group.derivedFieldMarks(
                    toolName: ToolVocabulary.agentsToolName, descriptors: descriptors, operations: fieldOperations,
                    personOnly: CatalogFieldMarks.restrictedFields, parentOnly: CatalogFieldMarks.restrictedFields)
            })
    }
}

extension AgentsTool: GraphQLCatalogGroupProviding {
    /// One group: the group `agents` of the endpoint of the tool
    /// (``AgentsGraph/catalogGroup``), for each grant.
    public var graphQLGroups: [GraphQLCatalogGroup] {
        [endpoint.catalogGroup]
    }
}
