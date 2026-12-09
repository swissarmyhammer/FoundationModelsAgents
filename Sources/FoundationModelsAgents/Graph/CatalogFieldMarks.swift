import FoundationModelsExtras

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
