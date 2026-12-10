import FoundationModelsExtras
import GraphQL

/// What the endpoints `agents` (``AgentsGraph``) and `schedules`
/// (``SchedulesGraph``) share for their field marks.
///
/// Each endpoint derives its marks one time, at init, from a group with no
/// marks (Extras `GraphQLCatalogGroup.derivedFieldMarks`). The derivation
/// also gives the `cursor` and the feed a mark with no operation.
enum CatalogFieldMarks {
    /// The endpoint of a group that only derives the marks.
    ///
    /// The derivation reads only the fields of the group and never calls its
    /// endpoint. The init of an endpoint cannot give itself before it has
    /// each property, thus the group of the derivation gets this closure.
    static let derivationEndpoint: @Sendable (String?) -> any GraphQLEndpoint = { _ in
        preconditionFailure("The derivation of the field marks calls no endpoint.")
    }

    /// The mutation fields of a group that only a person can select, or that
    /// a child run cannot select, by their names in the group: none, for each
    /// group of the package.
    ///
    /// A model, and a child run, can do each change that the user can (the
    /// user's decision D100 (a); /tmp/sah-shared/model-change-rule.md). The
    /// set states the behavior that the marks had before Extras made the
    /// parameter required.
    static let restrictedFields: Set<String> = []

    /// Gives the denial of the gate of a direct call of an endpoint, as the
    /// JSON text of the response, or `nil` when the call can run.
    ///
    /// A group resolver does not see the viewer, thus the gate makes the
    /// refusal of a mutation of a call whose origin is not known: no viewer,
    /// and no `ToolContext`. The name hints give the correction of a wrong
    /// name. A denial is final: the endpoint gives it and runs no resolver.
    ///
    /// - Parameters:
    ///   - query: The document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - endpoint: The endpoint of the call.
    ///   - schema: The schema of the gate of the endpoint, built one time.
    ///   - viewer: The client that makes the call, or `nil` for a model.
    ///   - nameHints: The name hints of the endpoint.
    /// - Returns: The response of the denial, or `nil`.
    /// - Throws: The error of the encode of the denial.
    static func gateDenial(
        query: String, variables: [String: Map], operationName: String?, endpoint: any GraphQLEndpoint,
        schema: GraphQLGateSchema, viewer: GraphQLViewer?, nameHints: [String: String]
    ) async throws -> String? {
        let denial = await GraphQLGate.check(
            query: query, variables: variables, operationName: operationName, endpoint: endpoint, schema: schema,
            viewer: viewer, checks: [], isChildRun: false, refusesUnknownCaller: true, nameHints: nameHints)
        return try denial?.responseJSON()
    }

    /// Derives the marks of an endpoint from a group with no marks.
    ///
    /// The one step that each endpoint shares: make the group of the
    /// derivation with ``derivationEndpoint``, derive the marks of its
    /// fields, and give them as `GraphQLFieldMarks`. Each endpoint gives
    /// only its group and the source of its declarations.
    ///
    /// - Parameters:
    ///   - group: Makes the group of the endpoint with no marks, over the
    ///     endpoint that it gets.
    ///   - marks: Derives the marks of the fields of that group.
    /// - Returns: The marks.
    static func derived(
        group: (_ endpoint: @escaping @Sendable (String?) -> any GraphQLEndpoint) -> GraphQLCatalogGroup,
        marks: (GraphQLCatalogGroup) -> [String: GraphQLFieldMark]
    ) -> GraphQLFieldMarks {
        GraphQLFieldMarks(marks(group(derivationEndpoint)))
    }
}
