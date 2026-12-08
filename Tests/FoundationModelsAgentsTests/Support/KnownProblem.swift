import Testing

/// One problem of a check that is open work of another card.
///
/// A known problem is exact: the text of the problem as the check gives it,
/// and the id of the card that does the work. ``expect(_:known:sourceLocation:)``
/// fails on each problem that is not in the list, and on each problem of the
/// list that the check does not give any more. Thus the list cannot hide a
/// new problem, and it cannot keep a problem that is gone.
struct KnownProblem: Sendable, Hashable {
    /// The ids of the cards that own the open work.
    enum Card {
        /// The pages of each list and each search: `first` and `after` on
        /// the endpoint, `limit` and `cursor` on the tool.
        static let pages = "01M988D6A98RY7VW99D93NSJSM"

        /// `find` as the search verb and alias.
        static let find = "01M989X53CH8XX87Z0M4J2VTAG"

        /// `tag <noun>` and `untag <noun>` with their verb aliases `label`
        /// and `unlabel`, for the agents and the schedules.
        static let tags = "01M99B9K9PGW0GR3Z4TS12H677"

        /// The Trash of an agent and of a schedule. At Extras 418e1fd, rule 7
        /// of the endpoint check asks for `emptyTrash(input: EmptyTrashInput!)`,
        /// and the column `trash` of the catalog check (and
        /// docs/SHARED-SURFACES.md) asks for an optional `input`. The endpoint
        /// follows the column; the coordinator decides the one form.
        static let trash = "01M99B9K0DART3KGVM97EXBGSF"

        /// The `schedules` tool (S5), with its own alias table: the
        /// operations of the Trash of a schedule file, on `ScheduleWriter`.
        static let schedulesTool = "01M98MEJ0V7JCW47JXE88D0530"

        /// The `schedules` endpoint (S6): the mutations and the item fields
        /// of the Trash of a schedule file.
        static let schedulesEndpoint = "01M98MEN9NGQGN7AV5ZZ7MWCSV"
    }

    /// The text of the problem, exactly as the check gives it.
    let text: String

    /// The id of the card that does the work.
    let card: String

    /// Holds the problems of a check to a list of known problems.
    ///
    /// - Parameters:
    ///   - problems: The problems that the check gives.
    ///   - known: The known problems, each with its card.
    ///   - sourceLocation: The place of the call, for the report.
    static func expect(
        _ problems: [String], known: [KnownProblem], sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let knownTexts = Set(known.map(\.text))
        let given = Set(problems)
        #expect(
            problems.filter { !knownTexts.contains($0) } == [],
            "a problem that is not in the list of known problems", sourceLocation: sourceLocation)
        #expect(
            known.filter { !given.contains($0.text) }.map { "\($0.text) (card \($0.card))" } == [],
            "a known problem is gone: remove it from the list", sourceLocation: sourceLocation)
    }
}
