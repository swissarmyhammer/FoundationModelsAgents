import Operations

/// Gives the text of a refusal of `OperationTool.perform(_:)`, as
/// `OperationTool.call(arguments:)` gives it to a model.
///
/// `perform(_:)` throws a refusal (an unknown op, a missing required field, a
/// decode failure). `call(arguments:)` returns the same refusal as its
/// corrective text. A test of a GraphQL-only operation runs it through
/// `perform(_:)` and keeps the checks of that text.
enum OperationRefusal {
    /// Runs `body`, and gives its answer, or the text of the refusal that it
    /// throws.
    ///
    /// - Parameter body: The call of `OperationTool.perform(_:)`.
    /// - Returns: The answer, or the text of the refusal.
    /// - Throws: Each error of `body` that is not a refusal: a failure of the
    ///   operation, or an error that is not an `OperationError`.
    static func text(of body: () async throws -> String) async throws -> String {
        do {
            return try await body()
        } catch let error as OperationError where isRefusal(error) {
            return error.description
        }
    }

    /// `true` for the errors that `OperationTool.call(arguments:)` returns as
    /// text: each error but a failure of the operation.
    ///
    /// - Parameter error: The error of `perform(_:)`.
    /// - Returns: `true` for a refusal.
    private static func isRefusal(_ error: OperationError) -> Bool {
        switch error {
        case .unknownOperation, .unnamedOperation, .graphQLOnlyOperation, .noToolOperations, .missingRequired,
            .sharedAlias, .conflictingParameter, .decodingFailed:
            return true
        case .encodingFailed, .executionFailed:
            return false
        }
    }
}
