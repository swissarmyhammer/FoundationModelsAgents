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

        /// Step 5 of the tool surface of 2026-12-08. The column `tags` of the
        /// catalog check asks the tool operation `edit <noun>` for `addTags`
        /// and `removeTags`. The endpoint has them. During the hold on the
        /// tool surface, the tool side is not built (decision of the
        /// coordinator, 2026-12-08): `edit agent` and `edit schedule` become
        /// GraphQL only at step 5, and the check then reads the field view.
        /// The same is true for the argument `filter` of `searchAgents` and
        /// `searchSchedules`, which the group check asks for: the operations
        /// `search agents` and `search schedules` get no `filter` during the
        /// hold.
        static let toolSurface = "01M9ASB9A6RRE8QBBW4HBD7YHF"

        /// The accepted design of the noun `schedule`: a schedule is in the
        /// user or the project layer, thus `add schedule` and `addSchedule`
        /// take `layer`, and the item has `layer`. At
        /// Extras 418e1fd, the table of the catalog contract gives the noun
        /// `schedule` no `layer` column; Extras must add it.
        static let scheduleLayerColumn = "01M98GH6T7Y2SSYXH546E1SVBP"

        /// The accepted design of the noun `schedule`: the findings of a
        /// schedule file are in `list diagnostics` and in the query
        /// `diagnostics`, and the item has `diagnostics`. At Extras 418e1fd,
        /// the table of the catalog contract gives the noun `schedule` no
        /// `diagnostics` column; Extras must add it.
        static let scheduleDiagnosticsColumn = "01M98GH6T7Y2SSYXH546E1SVBP"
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
