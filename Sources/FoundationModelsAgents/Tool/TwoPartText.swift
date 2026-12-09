import FoundationModelsExtras

/// The two texts of an error (Extras `docs/SHARED-SURFACES.md`, "The two-part
/// error"): the text for a person, and the text for a model.
///
/// The text for a person is in Apple's style. It names no operation, tool,
/// field or argument. The text for a model tells what to do next. It names
/// the field of the GraphQL group (``GroupCorrection``), or the operation of
/// the tool while the tool has that operation.
struct TwoPartText: Equatable, Sendable {
    /// The text for a person: the `message` of the error.
    let message: String

    /// The text for a model: the `correction` of the error.
    let correction: String
}

/// The words of a correction that names a field of a GraphQL group.
///
/// A model reaches each group through the `graphql` tool, thus each sentence
/// names the group and that tool.
enum GroupCorrection {
    /// The name of the tool that runs a GraphQL document.
    static let graphQLToolName = "graphql"

    /// The group of the agents.
    static let agents = AgentsGraph.endpointName

    /// The group of the schedules.
    static let schedules = SchedulesGraph.endpointName

    /// Gives the end of a sentence that tells a model to use a field of a
    /// group. The caller writes the start of the sentence, for example
    /// "To change it, ".
    ///
    /// - Parameters:
    ///   - call: The field and its arguments, for example
    ///     `update(input: {id: "reviewer", enabled: true})`.
    ///   - group: The name of the group, for example `agents`.
    /// - Returns: "use `<call>` in the group `<group>`, through the `graphql`
    ///   tool."
    static func use(_ call: String, in group: String) -> String {
        "use \(call) in the group `\(group)`, through the `\(graphQLToolName)` tool."
    }

    /// Gives the GraphQL value of a text: the text in double quotes.
    ///
    /// - Parameter text: The text, for example an id.
    /// - Returns: For example `"reviewer"`.
    static func quoted(_ text: String) -> String {
        "\"\(text)\""
    }
}

/// The codes of the GraphQL toolkit of Extras that the errors of this
/// package also give, so that the tool and the endpoint give the same code.
enum ToolkitCode {
    /// `NOT_FOUND`: the code of an id that names no item.
    static let notFound = GraphQLToolkitError.notFound(kind: "", id: "").code

    /// `INTERNAL`: the code of a failed access of a file.
    static let internalFailure = GraphQLToolkitError.internalFailure(detail: "").code
}
