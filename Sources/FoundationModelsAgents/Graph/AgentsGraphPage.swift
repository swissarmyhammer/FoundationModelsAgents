import FoundationModelsExtras

/// One page of a list of the `agents` endpoint: the `<Item>Page` type, with
/// `items` and `nextCursor` (`GraphQLPage` of FoundationModelsExtras).
///
/// The list pages the search entries of its items (``AgentsPaging``), and the
/// endpoint gives the GraphQL items of those entries. `Page` of Extras has no
/// public initializer, thus this type holds the items and the cursor of the
/// page.
struct AgentsGraphPage<Item: Sendable>: Sendable {
    /// The items of the page, in the order of the list.
    let items: [Item]

    /// The cursor of the next page, or `nil` on the last page.
    let nextCursor: String?

    /// Makes the page of the endpoint from a page of the list.
    ///
    /// - Parameters:
    ///   - page: The page of the list.
    ///   - item: Gives the item of the endpoint of one item of the list.
    init<Entry: Sendable>(_ page: Page<Entry>, item: (Entry) -> Item) {
        items = page.items.map(item)
        nextCursor = page.nextCursor
    }
}
