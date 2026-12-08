import FoundationModelsSkills

/// The pages of the lists of the `agents` tool and of the `agents` endpoint:
/// the agents and the schedules.
///
/// The tool and the endpoint cut each list with this one function, thus a
/// cursor of `list agents` is a cursor of the query `agents`, and a cursor of
/// `list schedules` is a cursor of the query `schedules`. The search has the
/// cursor of the metadata registry, not this one.
///
/// The function is the one list with a filter of the metadata registry
/// (`SearchQuery.listPage`). A filter is a query of the one query syntax: the
/// registry parses it, tests each item with it (it does not rank, and the list
/// keeps its order), and makes it a part of the identity of the list. Thus a
/// cursor of one filter, or of one session, does not open another list.
enum AgentsPaging {
    /// The name of the list of the agents: `list agents` and the query
    /// `agents`.
    static let agentsList = "agents"

    /// The name of the list of the schedules: `list schedules` and the query
    /// `schedules`.
    static let schedulesList = "schedules"

    /// The name of the argument of the session of the schedules, the start of
    /// its part of the identity of a list.
    private static let sessionArgument = "sessionId"

    /// Gives the part of the identity of a list of the schedules of one
    /// session.
    ///
    /// - Parameter session: The text of the id of the session, or `nil` for
    ///   the tasks of the host.
    /// - Returns: `sessionId=<id>`, or `sessionId=` for the host.
    static func sessionPart(_ session: String?) -> String {
        "\(sessionArgument)=\(session ?? "")"
    }

    /// Cuts one page of a list that is sorted by id, with a filter.
    ///
    /// The cursor is a keyset (`ListPaging` of FoundationModelsExtras): the id
    /// of the last item of the page is the order value and the id. Thus an
    /// item that a reload adds or removes before the cursor moves no other
    /// item: the next page gives no item two times and loses none. The agents
    /// of a catalog are sorted by id, and the schedules by their ULID, whose
    /// text has the same order.
    ///
    /// - Parameters:
    ///   - entries: The list, sorted by id.
    ///   - filter: The text of the filter, or `nil`. A blank text is no
    ///     filter.
    ///   - request: The size and the cursor of the call.
    ///   - name: The name of the list, ``agentsList`` or ``schedulesList``.
    ///   - parts: Each other value that changes the set of the items, for
    ///     example ``sessionPart(_:)``. The default has none.
    /// - Returns: The page, with the cursor of the next page while more items
    ///   follow.
    /// - Throws: `SearchQueryError` (`INVALID_QUERY`) for a filter that does
    ///   not parse, and `PageError.invalidCursor` for a cursor of another
    ///   list.
    static func page<Entry: SearchableMetadata>(
        of entries: [Entry], filter: String?, request: PageRequest, list name: String, parts: [String] = []
    ) throws -> Page<Entry> {
        try SearchQuery.listPage(
            of: entries, filter: filter, order: PageOrder { entry in .text(entry.id) }, request: request, list: name,
            parts: parts)
    }

    /// Gives the keys of a filter that no entry has, which tell why no entry
    /// passes it.
    ///
    /// - Parameters:
    ///   - filter: The text of the filter. It parses, because the page of the
    ///     filter parsed it.
    ///   - entries: The entries of the list, before the filter.
    /// - Returns: The keys.
    /// - Throws: `SearchQueryError` for a filter that does not parse.
    static func unknownKeys<Entry: SearchableMetadata>(of filter: String, in entries: [Entry]) throws -> [String] {
        try SearchQuery(parsing: filter, timeZone: .current).unknownKeys(in: entries)
    }
}
