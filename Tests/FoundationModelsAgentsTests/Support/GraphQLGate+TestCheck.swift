import FoundationModelsExtras
import GraphQL

extension GraphQLGate {
    /// Runs the gate for a test of a rule that is not the unknown-caller
    /// rule: a call that is not a child run, with no refusal of an unknown
    /// caller and no name hints.
    ///
    /// - Parameters:
    ///   - query: The document.
    ///   - variables: The values of the variables. The default has none.
    ///   - endpoint: The endpoint.
    ///   - viewer: The viewer of the call, or `nil` for a model.
    ///   - checks: The checks of each field. The default has none.
    /// - Returns: The first denial, or `nil`.
    static func testCheck(
        _ query: String, variables: [String: Map] = [:], endpoint: any GraphQLEndpoint, viewer: GraphQLViewer?,
        checks: [any GraphQLFieldCheck] = []
    ) async -> GraphQLFieldDenial? {
        await check(
            query: query, variables: variables, operationName: nil, endpoint: endpoint,
            schema: GraphQLGateSchema(endpoint: endpoint), viewer: viewer, checks: checks,
            isChildRun: false, refusesUnknownCaller: false, nameHints: [:])
    }
}
