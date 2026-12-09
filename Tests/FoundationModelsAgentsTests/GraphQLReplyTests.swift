import Testing

/// The reading of a GraphQL response in ``GraphQLReply``: the codes and the
/// corrections of the errors stay in line with the errors.
@Suite("GraphQL reply")
struct GraphQLReplyTests {
    /// The code of the second error of ``twoErrors``.
    private static let notFoundCode = "NOT_FOUND"

    /// The correction of the second error of ``twoErrors``.
    private static let correction = "Query again."

    /// A response with two errors: the first has no `extensions`, and the
    /// second has a code and a correction.
    private static let twoErrors = """
        {"errors": [{"message": "A fault."}, \
        {"message": "No item.", "extensions": {"code": "\(notFoundCode)", "correction": "\(correction)"}}]}
        """

    @Test("an error with no code keeps its place in the codes: nil at its place")
    func errorWithNoCodeKeepsItsPlace() throws {
        let reply = try GraphQLReply(Self.twoErrors)

        #expect(reply.codes == [nil, Self.notFoundCode])
    }

    @Test("an error with no correction keeps its place in the corrections: nil at its place")
    func errorWithNoCorrectionKeepsItsPlace() throws {
        let reply = try GraphQLReply(Self.twoErrors)

        #expect(reply.corrections == [nil, Self.correction])
    }
}
