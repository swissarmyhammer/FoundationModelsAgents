import Testing

/// Pins ``KnownProblem/expect(_:known:sourceLocation:)``: the list of known
/// problems cannot hide a new problem, and it cannot keep a problem that is
/// gone.
@Suite("Known problem")
struct KnownProblemTests {
    /// One known problem.
    private static let known = [KnownProblem(text: "The old problem.", card: KnownProblem.Card.pages)]

    @Test("the problems of the list pass")
    func listedProblemsPass() {
        KnownProblem.expect(["The old problem."], known: Self.known)
    }

    @Test("a problem that is not in the list fails")
    func newProblemFails() {
        withKnownIssue {
            KnownProblem.expect(["The old problem.", "A new problem."], known: Self.known)
        }
    }

    @Test("a problem of the list that is gone fails")
    func goneProblemFails() {
        withKnownIssue {
            KnownProblem.expect([], known: Self.known)
        }
    }
}
