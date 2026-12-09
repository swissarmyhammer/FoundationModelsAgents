import FoundationModelsExtras

/// The group `schedules` of the unified GraphQL namespace of a host (Extras
/// `docs/SHARED-SURFACES.md`, "The unified namespace", parts 3 to 5).
///
/// Each field of the group delegates to a root field of this endpoint, thus
/// the endpoint, its resolvers and its goldens do not change.
extension SchedulesGraph {
    /// The columns of the catalog noun `schedule`.
    static let catalogColumns: Set<GraphQLCatalogColumn> = [.enabled, .diagnostics, .search, .tags, .trash]

    /// The fields of the noun that are not standard, each with its verb and
    /// its noun: `startSchedule`, which the group names `start`.
    static let declaredExtraFields: [GraphQLCatalogGroup.ExtraField] = [
        GraphQLCatalogGroup.ExtraField(
            root: .mutation, packageField: "startSchedule", verb: "start", noun: SchedulesAliases.schedule.singular)
    ]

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
        Self.catalogGroup(sdl: schema, fieldMarks: fieldMarks) { [self] _ in self }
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
            owner: AgentsGraph.groupOwner,
            noun: SchedulesAliases.schedule,
            scope: endpointScope,
            sdl: sdl,
            standardFields: GraphQLCatalogGroup.standardFields(of: SchedulesAliases.schedule, columns: catalogColumns),
            declaredExtraFields: declaredExtraFields,
            feeds: GraphQLCatalogGroup.feeds(ofGroup: endpointName),
            fieldMarks: fieldMarks,
            endpoint: endpoint)
    }

    /// Derives the marks of the root fields from the declarations of the
    /// operations of the `schedules` tool.
    ///
    /// The group of the derivation has an endpoint that it never calls
    /// (``CatalogFieldMarks/derivationEndpoint``).
    ///
    /// - Parameters:
    ///   - sdl: The schema of the endpoint in SDL.
    ///   - tool: The `schedules` tool, whose declarations give the facts.
    /// - Returns: The marks.
    static func derivedFieldMarks(sdl: String, tool: any OperationDescribing) -> GraphQLFieldMarks {
        CatalogFieldMarks.derived(
            group: { endpoint in catalogGroup(sdl: sdl, fieldMarks: .none, endpoint: endpoint) },
            marks: { group in group.derivedFieldMarks(tool: tool) })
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
