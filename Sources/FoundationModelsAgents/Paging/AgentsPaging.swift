import FoundationModelsExtras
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

    /// Cuts one page of the list of the agents: the live agents and each
    /// agent copy in the Trash (``trashListPage(of:filter:request:list:)``).
    ///
    /// - Parameters:
    ///   - entries: The live agents and the copies in the Trash, in any order.
    ///   - filter: The text of the filter, or `nil`.
    ///   - request: The size and the cursor of the call.
    /// - Returns: The page.
    /// - Throws: `SearchQueryError` (`INVALID_QUERY`) for a filter that does
    ///   not parse, and `PageError.invalidCursor` for a cursor of another
    ///   list.
    static func agentsPage(
        of entries: [AgentSearchEntry], filter: String?, request: PageRequest
    ) throws -> Page<AgentSearchEntry> {
        try trashListPage(of: entries, filter: filter, request: request, list: agentsList)
    }

    /// Cuts one page of the list of a noun with a Trash: the live items and
    /// each item copy in the Trash. The agents and the schedules cut their
    /// lists with it.
    ///
    /// The registry tests each entry with the filter, and its default hides
    /// a copy in the Trash unless the filter names `trashed` (`is:trashed`).
    /// A filter that can keep a copy in the Trash (``listsTrash(_:)``) gives
    /// the one order of the Trash: the trash id descending
    /// (`Trash.isNewer(_:than:)`), with each live item that passes after the
    /// Trash. Each other list is sorted by id.
    ///
    /// - Parameters:
    ///   - entries: The live items and the copies in the Trash, in any order.
    ///   - filter: The text of the filter, or `nil`.
    ///   - request: The size and the cursor of the call.
    ///   - name: The name of the list, for example ``agentsList``.
    /// - Returns: The page.
    /// - Throws: `SearchQueryError` (`INVALID_QUERY`) for a filter that does
    ///   not parse, and `PageError.invalidCursor` for a cursor of another
    ///   list.
    static func trashListPage<Entry: TrashListEntry>(
        of entries: [Entry], filter: String?, request: PageRequest, list name: String
    ) throws -> Page<Entry> {
        guard listsTrash(filter) else {
            return try page(of: entries.sorted { $0.id < $1.id }, filter: filter, request: request, list: name)
        }
        return try SearchQuery.listPage(
            of: entries.sorted { (trashKey(of: $0), $0.id) > (trashKey(of: $1), $1.id) }, filter: filter,
            order: PageOrder(descending: true) { entry in .text(trashKey(of: entry)) }, request: request,
            list: name)
    }

    /// The order value of an entry in a list of the Trash: the trash id of a
    /// copy in the Trash, in one case (`Trash.trashIDKey(_:)`), so that the
    /// text order is the order of `Trash.isNewer(_:than:)`; an empty text for
    /// a live item, which comes after each copy.
    ///
    /// - Parameter entry: The entry.
    /// - Returns: The order value.
    private static func trashKey(of entry: some TrashListEntry) -> String {
        entry.trashed.map { Trash.trashIDKey($0.trashID) } ?? ""
    }

    /// Tells if a query names the key of the Trash, `trashed`
    /// (`Trash.metadataKey`): `is:trashed`, `not:trashed` or `trashed:<value>`.
    ///
    /// - Parameter text: The text of the query, or `nil`.
    /// - Returns: `true` when a term of the query reads the key. `false` for no
    ///   text and for a text that does not parse.
    static func namesTrash(_ text: String?) -> Bool {
        !trashTests(of: text).isEmpty
    }

    /// Tells if a filter can keep a copy in the Trash: a term `is:trashed` or
    /// `trashed:true`. Such a list has the one order of the Trash.
    ///
    /// - Parameter text: The text of the filter, or `nil`.
    /// - Returns: `true` when a term of the filter tests that the key is true.
    static func listsTrash(_ text: String?) -> Bool {
        trashTests(of: text).contains { test in
            switch test {
            case .isTrue: true
            case .field(_, let value): value.lowercased() == String(true)
            default: false
            }
        }
    }

    /// Gives each test of a query that reads the key of the Trash.
    ///
    /// - Parameter text: The text of the query, or `nil`.
    /// - Returns: The tests. None for no text and for a text that does not
    ///   parse.
    private static func trashTests(of text: String?) -> [SearchQuery.Test] {
        guard let text, let query = try? SearchQuery(parsing: text, timeZone: .current) else {
            return []
        }
        return query.expression.terms.map(\.test).filter { test in
            switch test {
            case .field(let key, _), .dates(let key, _), .isTrue(let key), .isNotTrue(let key):
                key == Trash.metadataKey
            case .word, .phrase, .reference:
                false
            }
        }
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

/// An entry of the list of a noun with a Trash: a live item, or an item copy
/// in the Trash of a write layer.
protocol TrashListEntry: SearchableMetadata {
    /// The copy in the Trash, or `nil` for a live item.
    var trashed: TrashedCopy? { get }
}

extension AgentSearchEntry: TrashListEntry {}
