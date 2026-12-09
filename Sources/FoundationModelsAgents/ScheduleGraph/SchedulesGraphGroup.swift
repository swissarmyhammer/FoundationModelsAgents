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
        group(fieldMarks: fieldMarks)
    }

    /// The group of this endpoint with the given marks.
    ///
    /// ``fieldMarks`` derives the marks from this group with no marks, thus
    /// the two use one form of the group.
    ///
    /// - Parameter fieldMarks: The marks of the root fields.
    /// - Returns: The group.
    func group(fieldMarks: GraphQLFieldMarks) -> GraphQLCatalogGroup {
        GraphQLCatalogGroup(
            name: Self.endpointName,
            owner: AgentsGraph.groupOwner,
            noun: SchedulesAliases.schedule,
            scope: scope,
            sdl: schema,
            standardFields: GraphQLCatalogGroup.standardFields(
                of: SchedulesAliases.schedule, columns: Self.catalogColumns),
            declaredExtraFields: Self.declaredExtraFields,
            feeds: GraphQLCatalogGroup.feeds(ofGroup: Self.endpointName),
            fieldMarks: fieldMarks,
            endpoint: { [self] _ in self })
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
