import FoundationModelsSkills

/// The filter of a list of the `agents` tool and of the `agents` endpoint:
/// `list agents` and `agents`, `list schedules` and `schedules`.
///
/// A filter is a query of the one query syntax, which the metadata registry
/// parses. It tests each item (`SearchQuery.matches(_:defaultQuery:)` with no
/// default query, the call form of a list): it does not rank, and
/// the list keeps its order. The tool and the endpoint read a filter with this
/// one type, thus the two sides give the same items for the same filter.
struct AgentsListFilter: Sendable {
    /// The query of the filter.
    let query: SearchQuery

    /// Reads the text of a filter.
    ///
    /// - Parameter text: The text, or `nil`. A text with no letter is no
    ///   filter, because the parameter is optional.
    /// - Returns: `nil` for no filter.
    /// - Throws: ``AgentSearchError/invalidQuery(message:)`` for a text that
    ///   does not parse.
    init?(_ text: String?) throws(AgentSearchError) {
        guard let text, AgentDefinitionRules.holdsText(text) else {
            return nil
        }
        query = try AgentSearchInput(query: text, cursor: nil).query
    }

    /// Gives the items that pass the filter, in the order of the list.
    ///
    /// - Parameters:
    ///   - items: The items of the list.
    ///   - entry: Gives the metadata of an item.
    /// - Returns: The items that pass, and the keys of the query that no item
    ///   of the list has, which tell why no item passes.
    func matching<Item, Entry: SearchableMetadata>(
        _ items: [Item], entry: (Item) -> Entry
    ) -> (items: [Item], unknownKeys: [String]) {
        let entries = items.map(entry)
        let passing = zip(items, entries).filter { _, entry in query.matches(entry, defaultQuery: nil) }.map(\.0)
        return (passing, passing.isEmpty ? query.unknownKeys(in: entries) : [])
    }
}
