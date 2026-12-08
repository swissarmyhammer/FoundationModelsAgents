import FoundationModelsExtras
import FoundationModelsSkills
import Graphiti
import GraphQL

// The search of the `agents` endpoint: `Query.searchAgents`, the search of the
// catalog contract (D251). The metadata registry owns the query syntax.

// MARK: - Types

/// The `AgentSearchItem` object: one agent of a page, with the parts of its
/// text that match. It has no score.
struct AgentsGraphSearchItem: Sendable {
    /// The agent.
    let item: AgentsGraphAgent

    /// The text of the id and the description of the agent, when a word of it
    /// matches the query.
    let snippets: [String]
}

/// One page of a search of the endpoint: the `AgentSearchPage` object and
/// the `ScheduleSearchPage` object, made from the page of `searchPage` of the
/// metadata registry.
///
/// Each item has one row (`SearchRow` of FoundationModelsExtras) at the same
/// place in `rows`: the row of the unified search, which the composer merges.
struct AgentsGraphSearchPage<Item: Sendable>: Sendable {
    /// The items, best first.
    let items: [Item]

    /// The row of each item, in the order of `items`.
    let rows: [SearchRow]

    /// The cursor of the next page, or `nil` on the last page.
    let nextCursor: String?

    /// The keys of the query that no item has.
    let unknownKeys: [String]

    /// The count of the matches of this page and of each page after it
    /// (`Page.total`), or `nil` when the search cannot count them.
    let total: Int?

    /// Makes the page of the endpoint from a page of hits.
    ///
    /// - Parameters:
    ///   - page: The page of `searchPage` of the metadata registry.
    ///   - noun: The noun of each row, in the plural, for example `agents`.
    ///   - item: Gives the item of the endpoint of one hit, or `nil` for a hit
    ///     that is no item of the endpoint. The page leaves out such a hit and
    ///     its row.
    init<Entry>(_ page: Page<SearchHit<Entry>>, noun: String, item: (SearchHit<Entry>) -> Item?) {
        let kept = page.items.compactMap { hit in item(hit).map { ($0, hit.row(noun: noun)) } }
        items = kept.map(\.0)
        rows = kept.map(\.1)
        nextCursor = page.nextCursor
        unknownKeys = page.unknownKeys
        total = page.total
    }
}

extension AgentsGraphSearchPage {
    /// The `<Item>SearchPage` type of the search of a noun: `items`, `rows`,
    /// `nextCursor`, `unknownKeys` and `total`. The endpoint adds the shared
    /// type `SearchRow` (`addUnifiedSearchTypes()`).
    ///
    /// - Parameters:
    ///   - name: The GraphQL name of the type, for example `AgentSearchPage`.
    ///   - noun: The noun of the items.
    /// - Returns: The type.
    static func type<Resolver: Sendable, Context: Sendable>(
        as name: String, noun: NounAliasTable
    ) -> TypeComponent<Resolver, Context> {
        Type(AgentsGraphSearchPage<Item>.self, as: name) {
            Field(GraphQLPage.itemsField, at: \.items).description("The \(noun.plural), the best match first.")
            Field("rows", at: \.rows)
                .description("The row of the unified search of each item, in the order of items.")
            Field(GraphQLPage.nextCursorField, at: \.nextCursor)
                .description("The cursor of the next page, for after. Null on the last page.")
            Field(GraphQLPage.unknownKeysField, at: \.unknownKeys)
                .description("The keys of the query that no \(noun.singular) has. Such a key matches no \(noun.singular).")
            Field(GraphQLPage.totalField, at: \.total).description(AgentsGraphPage<Item>.totalText)
        }
        .description("One page of a search of the \(noun.plural).")
    }
}

/// The arguments of `Query.searchAgents`.
struct AgentsGraphSearchArguments: Codable, Sendable {
    /// The text of the query.
    let query: String

    /// The most agents of the page, or `nil` for `ListPaging.defaultSize`.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The filter: each match passes each of its terms. `nil` for no filter.
    let filter: String?
}

// MARK: - Resolver

extension AgentsGraphResolver {
    /// The text of the argument `filter` of `searchAgents` and of
    /// `searchSchedules`.
    static let searchFilterText =
        SearchQuery.syntaxSummary + " The page has only the matches that pass each term. The filter does not change "
        + "the order. Omit it for no filter."

    /// Resolves `Query.searchAgents`.
    ///
    /// The search covers each agent that `agents` gives. It uses the search of
    /// the oldest runner of the registry, which the tool uses too. A registry
    /// with no runner has no model, thus its search has the keyword rank.
    ///
    /// The search waits for each reload that is in progress, then it reads the
    /// current catalog, which can be newer than the catalog of the call.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The query and the page.
    /// - Returns: The page.
    /// - Throws: ``AgentsGraphError/catalogNotLoaded`` before the first load of
    ///   the registry. `INVALID_QUERY` for a query that does not parse,
    ///   `INVALID_CURSOR` for a wrong cursor, and `INVALID_PAGE_SIZE` for a
    ///   `first` below one. The error of the search.
    func searchAgents(
        context: AgentsGraphContext, arguments: AgentsGraphSearchArguments
    ) async throws -> AgentsGraphSearchPage<AgentsGraphSearchItem> {
        try await context.build.progress.wait()
        guard let catalog = context.build.loadedCatalog() else {
            throw AgentsGraphError.catalogNotLoaded
        }
        let input = try AgentSearchInput(query: arguments.query, filter: arguments.filter, cursor: nil)
        let search = directory.runners.first?.agentSearch ?? AgentSearch(build: context.build)
        let page = try await search.searchPage(
            input, first: arguments.first, after: arguments.after,
            visible: { catalog.definition(named: $0) != nil })
        return AgentsGraphSearchPage(page, noun: AgentsAliases.agent.plural) { hit in
            catalog.definition(named: hit.id).map { definition in
                AgentsGraphSearchItem(
                    item: AgentsGraphAgent(definition, in: catalog),
                    snippets: hit.snippet.flatMap { $0.ranges.isEmpty ? nil : [$0.text] } ?? [])
            }
        }
    }
}

// MARK: - Schema

extension AgentsGraphAPI {
    /// The `AgentSearchItem` type.
    ///
    /// - Returns: The type.
    static func searchItemType() -> SchemaType {
        Type(AgentsGraphSearchItem.self, as: "AgentSearchItem") {
            Field("item", at: \.item).description("The agent.")
            Field("snippets", at: \.snippets)
                .description("The sentence of the description or the body with the most words of the query. Empty when no word of the query is in them.")
        }
        .description("One agent of a search.")
    }

    /// The `Query.searchAgents` field.
    ///
    /// - Returns: The field.
    static func searchAgentsField() -> QueryField {
        Field("searchAgents", at: AgentsGraphResolver.searchAgents) {
            Argument("query", at: \.query).description(SearchQuery.syntaxSummary)
            Argument(GraphQLPage.firstArgument, at: \.first).defaultValue(ListPaging.defaultSize)
                .description(ListPaging.firstText)
            Argument("after", at: \.after)
                .description("The nextCursor of the page before, with the same query. Omit it for the first page.")
            Argument("filter", at: \.filter).description(AgentsGraphResolver.searchFilterText)
        }
        .description(
            "Searches the agents of the catalog of the session folder. Gives INVALID_QUERY, INVALID_CURSOR or "
                + "INVALID_PAGE_SIZE for a wrong argument.")
    }
}
