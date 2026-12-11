import FoundationModelsExtras
import Graphiti
import GraphQL

/// The one maker of the schema-only form of a group of this package: the
/// groups `agents` and `schedules` (``AgentsGraph/schemaOnlyGroup()`` and
/// ``SchedulesGraph/schemaOnlyGroup()``).
enum SchemaOnlyCatalogGroup {
    /// Makes the schema-only form of a group.
    ///
    /// The SDL is the printed schema of `schema`, the same schema builder
    /// that the live endpoint uses, and the endpoint carries that schema as
    /// its `executableSchema`, built in Swift: a gate then reads the
    /// defaults that the SDL text does not hold. The endpoint of the group is an Extras
    /// `SchemaOnlyGraphQLEndpoint`: each call gets `STORE_NOT_BOUND`.
    ///
    /// - Parameters:
    ///   - schema: Builds the schema of the endpoint, with no store.
    ///   - name: The name of the endpoint.
    ///   - version: The version of the schema.
    ///   - scope: The scope of the endpoint.
    ///   - nameHints: The name hints of the endpoint.
    ///   - marks: Derives the field marks from the SDL.
    ///   - catalogGroup: Makes the group from the SDL, the marks and the
    ///     endpoint, as the live group does.
    /// - Returns: The group.
    /// - Throws: An error of the schema builder.
    static func make<Resolver, Context>(
        schema: () throws -> Schema<Resolver, Context>, name: String, version: String,
        scope: GraphQLEndpointScope, nameHints: [String: String], marks: (String) -> GraphQLFieldMarks,
        catalogGroup: (String, GraphQLFieldMarks, @escaping @Sendable (String?) -> any GraphQLEndpoint)
            -> GraphQLCatalogGroup
    ) throws -> GraphQLCatalogGroup {
        let executableSchema = try schema().schema
        let sdl = printSchema(schema: executableSchema)
        let fieldMarks = marks(sdl)
        let endpoint = SchemaOnlyGraphQLEndpoint(
            name: name, version: version, scope: scope, schema: sdl, executableSchema: executableSchema,
            fieldMarks: fieldMarks, nameHints: nameHints)
        return catalogGroup(sdl, fieldMarks) { _ in endpoint }
    }
}
