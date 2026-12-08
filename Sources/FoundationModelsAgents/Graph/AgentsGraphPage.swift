import FoundationModelsExtras
import Graphiti

/// One page of a list of the `agents` endpoint and of the `schedules`
/// endpoint: the `<Item>Page` type, with
/// `items`, `nextCursor`, `unknownKeys` and `total` (`GraphQLPage` of
/// FoundationModelsExtras).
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

    /// The filter keys that no item of the list has, sorted: empty unless a
    /// filtered first page is empty (`Page.unknownKeys`).
    let unknownKeys: [String]

    /// The count of the items that match the request (`Page.total`), or
    /// `nil` when the list cannot count them.
    let total: Int?

    /// The text of the field `total` of each page type of this package: the
    /// text of `total` of the shared page of Extras, which Extras does not
    /// make public.
    static var totalText: String {
        "The count of the items that match the request, when the list can count them with no extra read. Null when it "
            + "cannot."
    }

    /// Makes the page of the endpoint from a page of the list.
    ///
    /// - Parameters:
    ///   - page: The page of the list.
    ///   - item: Gives the item of the endpoint of one item of the list, or
    ///     `nil` for an entry that is no item of the endpoint, which the page
    ///     then leaves out.
    init<Entry: Sendable>(_ page: Page<Entry>, item: (Entry) -> Item?) {
        items = page.items.compactMap(item)
        nextCursor = page.nextCursor
        unknownKeys = page.unknownKeys
        total = page.total
    }
}

extension AgentsGraphPage {
    /// The `<Item>Page` type of a list: `items`, `nextCursor`,
    /// `unknownKeys` and `total`, the shape of `GraphQLPage` of FoundationModelsExtras. The `agents` endpoint and
    /// the `schedules` endpoint add it for their lists.
    ///
    /// - Parameter itemType: The GraphQL name of the type of an item, for
    ///   example `Agent`. The Swift type of an item is the generic `Item`.
    /// - Returns: The type, for example `AgentPage`.
    static func type<Resolver: Sendable, Context: Sendable>(itemType: String) -> TypeComponent<Resolver, Context> {
        Type(AgentsGraphPage<Item>.self, as: GraphQLPage.typeName(itemType: itemType)) {
            Field(GraphQLPage.itemsField, at: \.items).description("The items of the page, in the order of the list.")
            Field(GraphQLPage.nextCursorField, at: \.nextCursor)
                .description("The cursor of the next page, for the argument after. Null on the last page.")
            Field(GraphQLPage.unknownKeysField, at: \.unknownKeys)
                .description("The filter keys that no item of the list has, sorted. Empty unless a filtered first page is empty.")
            Field(GraphQLPage.totalField, at: \.total).description(totalText)
        }
        .description("One page of a list of \(itemType) items.")
    }
}
