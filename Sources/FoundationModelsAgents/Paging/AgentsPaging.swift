import FoundationModelsExtras

/// The pages of the lists of the `agents` tool and of the `agents` endpoint:
/// the agents and the schedules.
///
/// The tool and the endpoint cut each list with this one function, thus a
/// cursor of `list agents` is a cursor of the query `agents`, and a cursor of
/// `list schedules` is a cursor of the query `schedules`. The search has the
/// cursor of the metadata registry, not this one.
enum AgentsPaging {
    /// Cuts one page of a list that is sorted by id.
    ///
    /// The cursor is a keyset (`ListPaging` of FoundationModelsExtras): the id
    /// of the last item of the page is the order value and the id. Thus an
    /// item that a reload adds or removes before the cursor moves no other
    /// item: the next page gives no item two times and loses none. The agents
    /// of a catalog are sorted by id, and the schedules by their ULID, whose
    /// text has the same order.
    ///
    /// - Parameters:
    ///   - items: The list, sorted by id.
    ///   - id: Gives the id of an item.
    ///   - request: The size and the cursor of the call.
    /// - Returns: The page, with the cursor of the next page while more items
    ///   follow.
    /// - Throws: `PageError.invalidCursor` for a cursor of another kind of
    ///   list.
    static func page<Item: Sendable>(
        of items: [Item], id: @escaping @Sendable (Item) -> String, request: PageRequest
    ) throws(PageError) -> Page<Item> {
        try ListPaging.page(of: items, id: id, order: PageOrder { item in .text(id(item)) }, request: request)
    }
}
