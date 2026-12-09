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
}
