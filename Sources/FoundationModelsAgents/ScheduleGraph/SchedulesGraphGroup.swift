import FoundationModelsExtras

/// The group `schedules` of the unified GraphQL namespace of a host (Extras
/// `docs/SHARED-SURFACES.md`, "The unified namespace", parts 3 to 5).
///
/// Each field of the group delegates to a root field of this endpoint, thus
/// the endpoint, its resolvers and its goldens do not change.
extension SchedulesGraph {
    /// The columns of the catalog noun `schedule`.
    static let catalogColumns: Set<GraphQLCatalogColumn> = [.enabled, .diagnostics, .search, .tags, .trash]

    /// The fields of the noun that are not standard: `startSchedule`, which
    /// the group names `start` by its verb and its noun, and `machines`,
    /// which is not a verb and a noun, thus it keeps its package name.
    static let declaredExtraFields: [GraphQLCatalogGroup.ExtraField] = [
        GraphQLCatalogGroup.ExtraField(
            root: .mutation, packageField: "startSchedule", verb: "start", noun: SchedulesAliases.schedule.singular),
        GraphQLCatalogGroup.ExtraField(root: .query, packageField: machinesField)
    ]

    /// The name of the query of the Macs of the user.
    static let machinesField = "machines"

    /// The group of this endpoint.
    ///
    /// The standard fields come from the noun table and the columns: `list`,
    /// `show`, `search`, `diagnostics`, `cursor`, `add`, `update`, `trash`,
    /// `restore` and `emptyTrash`. `update(input: { enabled })` turns a
    /// schedule on and off. The texts of the group come from the noun table.
    ///
    /// The endpoint has the scope of the server: the group gives this one
    /// endpoint for each session, and for no session.
    public var catalogGroup: GraphQLCatalogGroup {
        Self.catalogGroup(sdl: schema) { [self] _ in self }
    }

    /// The group of the endpoint, with the given SDL and endpoint.
    ///
    /// ``catalogGroup`` and ``schemaOnlyGroup()`` use this one form of the
    /// group.
    ///
    /// - Parameters:
    ///   - sdl: The schema of the endpoint in SDL.
    ///   - endpoint: Gives the endpoint for the id of a session, or for `nil`.
    /// - Returns: The group.
    static func catalogGroup(
        sdl: String, endpoint: @escaping @Sendable (String?) -> any GraphQLEndpoint
    ) -> GraphQLCatalogGroup {
        GraphQLCatalogGroup(
            name: endpointName,
            owner: AgentsGraph.groupOwner,
            noun: SchedulesAliases.schedule,
            scope: endpointScope,
            sdl: sdl,
            standardFields: GraphQLCatalogGroup.standardFields(of: SchedulesAliases.schedule, columns: catalogColumns),
            declaredExtraFields: declaredExtraFields,
            feeds: GraphQLCatalogGroup.feeds(ofGroup: endpointName),
            fieldMarks: .none,
            endpoint: endpoint)
    }

    /// The group `schedules` with its schema and no store, for the one
    /// endpoint that a host composes at its start, before a session exists.
    ///
    /// The group has the same SDL, fields, feeds and name hints
    /// as ``catalogGroup``: the SDL comes from the same schema builder, and the
    /// hints from the same static source. It needs no
    /// scheduler: it opens no store, starts no task and reads no file. Each
    /// call of its endpoint gets `STORE_NOT_BOUND` (Extras
    /// `SchemaOnlyGraphQLEndpoint`): the host binds the endpoint at the call
    /// (`GraphQLCatalogGroup.with(endpoint:)`).
    ///
    /// - Returns: The group.
    /// - Throws: An error of the schema builder.
    public static func schemaOnlyGroup() throws -> GraphQLCatalogGroup {
        try SchemaOnlyCatalogGroup.make(
            schema: SchedulesGraphAPI.makeSchema, name: endpointName, version: schemaVersion, scope: endpointScope,
            nameHints: nameHints,
            catalogGroup: { sdl, endpoint in catalogGroup(sdl: sdl, endpoint: endpoint) })
    }
}

extension SchedulesTool: GraphQLCatalogGroupProviding {
    /// The group `schedules` of the endpoint that the host gave
    /// ``make(runner:machineName:sessionFolder:graph:)``
    /// (``SchedulesGraph/catalogGroup``), or no group when the host gave no
    /// endpoint.
    public var graphQLGroups: [GraphQLCatalogGroup] {
        graph.map { graph in [graph.catalogGroup] } ?? []
    }
}
