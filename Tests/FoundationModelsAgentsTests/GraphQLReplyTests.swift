import Testing

/// The reading of a GraphQL response in ``GraphQLReply``: the codes and the
/// corrections of the errors stay in line with the errors.
@Suite("GraphQL reply")
struct GraphQLReplyTests {
    /// The code of the second error of ``twoErrors``.
    private static let notFoundCode = "NOT_FOUND"

    /// A response with two errors: the first has no `extensions`, and the
    /// second has a code and a correction.
    private static let twoErrors = """
        {"errors": [{"message": "A fault."}, \
        {"message": "No item.", "extensions": {"code": "\(notFoundCode)", "correction": "Query again."}}]}
        """

    @Test("an error with no code keeps its place in the codes, in line with the corrections")
    func errorWithNoCodeKeepsItsPlace() throws {
        let reply = try GraphQLReply(Self.twoErrors)

        #expect(reply.codes.count == reply.corrections.count)
    }
}
