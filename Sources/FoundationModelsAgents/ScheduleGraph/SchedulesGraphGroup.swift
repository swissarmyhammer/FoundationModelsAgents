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

    /// The operations of the `schedules` tool that do the work of each field
    /// whose set is not the derived set, by the name of the field in the
    /// group.
    ///
    /// `machines` is not a verb and a noun, and the tool has no operation of
    /// its own for it (no new tool operation, decided 2026-12-08). It reads
    /// the schedules and the machines files and changes nothing, thus it
    /// does the work of `list schedules`, a read. It is a SECOND field of
    /// that operation (``secondOperationFields``): the gate sees
    /// `list schedules` on it, and the operation check of Extras keeps
    /// reading `Query.schedules` for the names and the shape.
    static let fieldOperations = [machinesField: [SchedulesList.opString]]

    /// The root fields that do the work of an operation but are not the
    /// field of that operation (Extras `GraphQLFieldMark.isOperationField`
    /// false), by their coordinate.
    static let secondOperationFields: Set = ["Query.\(machinesField)"]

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
    /// operations of the `schedules` tool. The marks read the field view of
    /// the tool: each operation whose exposure includes GraphQL.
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
            marks: { group in
                var marks = group.derivedFieldMarks(
                    toolName: tool.name, descriptors: tool.fieldOperationDescriptors, operations: fieldOperations,
                    personOnly: CatalogFieldMarks.restrictedFields, parentOnly: CatalogFieldMarks.restrictedFields)
                for coordinate in secondOperationFields {
                    guard let mark = marks[coordinate] else { continue }
                    marks[coordinate] = GraphQLFieldMark(
                        externalViewer: mark.externalViewer, operations: mark.operations, parentOnly: mark.parentOnly,
                        personOnly: mark.personOnly, isOperationField: false)
                }
                return marks
            })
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
