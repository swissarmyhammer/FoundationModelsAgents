import FoundationModelsExtras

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
    /// run. `agentRuns` is not a verb and a noun, thus it keeps its package
    /// name. `send caller` has no field: only a run has a caller.
    static let declaredExtraFields: [GraphQLCatalogGroup.ExtraField] = [
        GraphQLCatalogGroup.ExtraField(
            root: .query, packageField: "agentRun", verb: "check", noun: AgentsAliases.agent.singular),
        GraphQLCatalogGroup.ExtraField(root: .query, packageField: "agentRuns"),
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
        GraphQLCatalogGroup(
            name: Self.endpointName,
            owner: Self.groupOwner,
            noun: AgentsAliases.agent,
            scope: scope,
            sdl: schema,
            standardFields: GraphQLCatalogGroup.standardFields(of: AgentsAliases.agent, columns: Self.catalogColumns),
            declaredExtraFields: Self.declaredExtraFields,
            feeds: GraphQLCatalogGroup.feeds(ofGroup: Self.endpointName),
            fieldMarks: fieldMarks,
            endpoint: { [self] _ in self })
    }
}

extension AgentsTool: GraphQLCatalogGroupProviding {
    /// One group: the group `agents` of the endpoint of the tool
    /// (``AgentsGraph/catalogGroup``), for each grant.
    public var graphQLGroups: [GraphQLCatalogGroup] {
        [endpoint.catalogGroup]
    }
}
