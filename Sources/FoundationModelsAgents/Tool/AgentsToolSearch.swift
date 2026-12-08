import FoundationModels
import FoundationModelsExtras
import FoundationModelsSkills
import Operations

/// Searches the agents with the query syntax of the metadata registry
/// (`search agents`), the search of the catalog contract (D251).
///
/// `find` is the search verb alias of the contract (`NounAliasTable` of
/// Extras), thus `find agents` is this operation. The search covers each
/// agent that `list agents` shows, also an agent that is off: `enabled:true`
/// in the query keeps only the agents that the caller can start, and the
/// guide of `query` says so.
@Generable
@Operation(
    verb: "search", noun: "agents",
    description: "Search the agents with a query. You get one page, the best matches first, and the cursor of the next page.",
    isReadOnly: true)
struct SearchAgents {
    /// The text of the query. The metadata registry gives the guide, and
    /// ``AgentsToolGuides/query`` adds the key that keeps the agents that can
    /// start.
    @Guide(description: AgentsToolGuides.query)
    var query: String

    /// The most agents of the page, or `nil` for `ListPaging.defaultSize`.
    @Guide(description: AgentsToolGuides.limit)
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page.
    @Guide(description: AgentsToolGuides.cursor)
    var cursor: String?
}

extension SearchAgents {
    /// Gives one line for each agent of the page, as `list agents` does. The
    /// search covers the agents that `list agents` shows.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The answer of
    ///   ``AgentsToolContext/searchAnswer(query:limit:cursor:among:)``.
    /// - Throws: The error of the search.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await context.searchAnswer(query: query, limit: limit, cursor: cursor, among: context.listedAgents)
    }
}

extension AgentsToolContext {
    /// The agents of one page, and the cursor of the next page.
    private struct Page {
        /// The agents, best first.
        var agents: [AgentDefinition]

        /// The cursor of the next page, or `nil` on the last page.
        var next: SearchCursor?
    }

    /// Gives the answer of `list agents`: one page of the listed agents, in
    /// catalog order (``AgentsPaging``).
    ///
    /// A filter is a test of each agent (``AgentsListFilter``), not a search. A
    /// search ranks, and it can give an agent that does not have the words. A
    /// call with a filter waits for each reload in progress, as a search does.
    ///
    /// - Parameters:
    ///   - filter: The text of the query, or `nil` for each agent.
    ///   - request: The size and the cursor of the page.
    /// - Returns: The lines, the cursor of the next page and the delegation
    ///   sentence, or the text that there is no agent or no match, with each
    ///   key of the query that no listed agent has. A corrective for a query
    ///   that does not parse.
    /// - Throws: A cancellation, the error of the token counter, or
    ///   `PageError.invalidCursor` for a cursor of another list.
    func listAnswer(filter: String?, request: PageRequest) async throws -> AgentsToolAnswer {
        let listFilter: AgentsListFilter?
        do throws(AgentSearchError) {
            listFilter = try AgentsListFilter(filter)
        } catch {
            return .corrective(AgentsToolText.refusal(of: error))
        }
        if listFilter != nil {
            try await runner.registry.currentBuild.progress.wait()
        }
        let catalog = runner.registry.catalog()
        let listed = listedAgents(in: catalog)
        guard !listed.isEmpty else {
            return .success(AgentsToolText.noAgents)
        }
        let agents: [AgentDefinition]
        if let listFilter {
            let matching = listFilter.matching(listed) { AgentSearchEntry($0, in: catalog) }
            guard !matching.items.isEmpty else {
                return .success(AgentsToolText.noMatchingAgents(unknownKeys: matching.unknownKeys))
            }
            agents = matching.items
        } else {
            agents = listed
        }
        let page = try AgentsPaging.page(of: agents, id: { agent in agent.id }, request: request)
        let pages = AgentsToolPage(
            op: ListAgents.opString, moreSentence: AgentsToolText.moreAgents,
            sameParameters: listFilter.map { _ in ["filter"] } ?? [])
        let budget = ToolContext.current?.modelTextBudget
        return .success(try await AgentsToolText.agentsPage(page, pages: pages, in: budget))
    }

    /// Searches `agents`, and gives the answer of `search agents`.
    ///
    /// A page has `limit` agents, or `ListPaging.defaultSize` with no
    /// `limit`. When the page does not fit the text budget of the call, it has
    /// the agents that fit, and the cursor of the rest. The metadata registry
    /// owns the cursor of a search.
    ///
    /// - Parameters:
    ///   - query: The text of the query.
    ///   - limit: The most agents to give, or `nil` for
    ///     `ListPaging.defaultSize`.
    ///   - cursor: The text of the cursor, or `nil` for the first page.
    ///   - visibleAgents: Gives the agents that the caller can see. The call
    ///     waits for each reload in progress before it reads them.
    /// - Returns: The lines, or the text that no agent matches. A corrective
    ///   for a query, a limit or a cursor that is not valid.
    /// - Throws: A cancellation, or the error of the embedder or of the token
    ///   counter.
    func searchAnswer(
        query: String, limit: Int?, cursor: String?, among visibleAgents: () -> [AgentDefinition]
    ) async throws -> AgentsToolAnswer {
        guard AgentDefinitionRules.holdsText(query) else {
            return .corrective(AgentsToolText.blankQuery)
        }
        return try await AgentsToolPage.answer(limit: limit, cursor: nil) { request in
            try await searchPage(query: query, size: request.size, cursor: cursor, among: visibleAgents)
        }
    }

    /// Gives one page of a search of `agents`.
    ///
    /// - Parameters:
    ///   - query: The text of the query. It holds text.
    ///   - size: The most agents of the page.
    ///   - cursor: The text of the cursor, or `nil` for the first page.
    ///   - visibleAgents: Gives the agents that the caller can see.
    /// - Returns: The lines, or the text that no agent matches. A corrective
    ///   for a query or a cursor that is not valid.
    /// - Throws: A cancellation, or the error of the embedder or of the token
    ///   counter.
    private func searchPage(
        query: String, size: Int, cursor: String?, among visibleAgents: () -> [AgentDefinition]
    ) async throws -> AgentsToolAnswer {
        try await runner.registry.currentBuild.progress.wait()
        let agents = visibleAgents()
        guard !agents.isEmpty else {
            return .success(AgentsToolText.noAgents)
        }
        let agentsByID = Dictionary(uniqueKeysWithValues: agents.map { ($0.id, $0) })
        let search = runner.agentSearch
        do {
            let input = try AgentSearchInput(query: query, cursor: cursor)
            var unknownKeys: [String] = []
            func page(_ limit: Int, after cursor: SearchCursor?) async throws -> Page {
                let page = try await search.search(
                    query: input.query, limit: limit, cursor: cursor, visible: { agentsByID[$0] != nil })
                unknownKeys = page.unknownKeys
                return Page(agents: page.hits.compactMap { agentsByID[$0.id] }, next: page.next)
            }
            let budget = ToolContext.current?.modelTextBudget
            let found: Page
            if let budget, let room = await budget.tokensForOneResult() {
                found = try await Self.fittingPage(of: size, after: input.cursor, reading: page) { page in
                    try await budget.countTokens(AgentsToolText.searchPage(page.agents, next: page.next)) <= room
                }
            } else {
                found = try await page(size, after: input.cursor)
            }
            guard !found.agents.isEmpty else {
                return .success(AgentsToolText.noMatchingAgents(unknownKeys: unknownKeys))
            }
            return .success(try await AgentsToolText.searchPage(found.agents, next: found.next, in: budget))
        } catch let error as AgentSearchError {
            return .corrective(AgentsToolText.refusal(of: error))
        } catch is SearchCursorMismatch {
            return .corrective(AgentsToolText.refusal(of: AgentSearchError.invalidCursor))
        }
    }

    /// Gives the longest page of at most `size` agents that fits.
    ///
    /// The first search reads one agent. Each later search continues from the
    /// cursor of that agent. Thus a selection model answers one time, and each
    /// page has the order of that answer.
    ///
    /// - Parameters:
    ///   - size: The most agents of the page.
    ///   - cursor: The cursor of the page, or `nil` for the first page.
    ///   - read: Reads a page with a limit, after a cursor.
    ///   - fits: Tells if the text of a page fits.
    /// - Returns: The page. It has one agent when no page fits.
    /// - Throws: The error of `read` or of `fits`.
    private static func fittingPage(
        of size: Int, after cursor: SearchCursor?, reading read: (Int, SearchCursor?) async throws -> Page,
        fits: (Page) async throws -> Bool
    ) async throws -> Page {
        let first = try await read(1, cursor)
        guard size > 1, let rest = first.next else { return first }
        func extended(by count: Int) async throws -> Page {
            let more = try await read(count, rest)
            return Page(agents: first.agents + more.agents, next: more.next)
        }
        let whole = try await extended(by: size - 1)
        if try await fits(whole) { return whole }
        // A binary search for the longest page: each step keeps one of the two halves.
        let halves = 2
        var best = first
        var low = 1
        var high = whole.agents.count - first.agents.count - 1
        while low <= high {
            let middle = low + (high - low) / halves
            let candidate = try await extended(by: middle)
            if try await fits(candidate) {
                best = candidate
                low = middle + 1
            } else {
                high = middle - 1
            }
        }
        return best
    }
}
