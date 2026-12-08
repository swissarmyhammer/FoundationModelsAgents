import FoundationModels
import FoundationModelsExtras
import FoundationModelsSkills
import Operations

/// Searches the agents with the query syntax of the metadata registry
/// (`search agents`), the search of the catalog contract (D251).
@Generable
@Operation(
    verb: "search", noun: "agents",
    description: "Search the agents with a query. You get one page, the best matches first, and the cursor of the next page.",
    isReadOnly: true)
struct SearchAgents {
    /// The text of the query. The metadata registry gives the guide.
    @Guide(description: SearchQuery.syntaxSummary)
    var query: String

    /// The most agents of the page, or `nil` for as many agents as fit.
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
    /// A filter is a test of each agent (`SearchQuery.matches`), not a search. A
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
        let query: SearchQuery?
        do throws(AgentSearchError) {
            query = try filter.map { text throws(AgentSearchError) in try AgentSearchInput(query: text, cursor: nil).query }
        } catch {
            return .corrective(AgentsToolText.refusal(of: error))
        }
        if query != nil {
            try await runner.registry.currentBuild.progress.wait()
        }
        let catalog = runner.registry.catalog()
        let listed = listedAgents(in: catalog)
        guard !listed.isEmpty else {
            return .success(AgentsToolText.noAgents)
        }
        let agents: [AgentDefinition]
        if let query {
            let entries = listed.map { AgentSearchEntry($0, in: catalog) }
            let ids = Set(entries.filter(query.matches).map(\.id))
            guard !ids.isEmpty else {
                return .success(AgentsToolText.noMatchingAgents(unknownKeys: query.unknownKeys(in: entries)))
            }
            agents = listed.filter { ids.contains($0.id) }
        } else {
            agents = listed
        }
        let page = try AgentsPaging.page(of: agents, id: { agent in agent.id }, request: request)
        let pages = AgentsToolPage(
            op: ListAgents.opString, moreSentence: AgentsToolText.moreAgents, sameParameters: filter.map { _ in ["filter"] } ?? [])
        return .success(try await AgentsToolText.agentsPage(page, pages: pages, in: ToolContext.current?.modelTextBudget))
    }

    /// Searches `agents`, and gives the answer of `search agents` and
    /// `find agents`.
    ///
    /// With no `limit`, the answer has the agents that fit the text budget of
    /// the call, and the cursor of the rest. A call with no budget gives each
    /// match.
    ///
    /// - Parameters:
    ///   - query: The text of the query.
    ///   - limit: The most agents to give, or `nil` for as many as fit.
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
        guard limit.map({ $0 >= 1 }) ?? true else {
            return .corrective(AgentsToolText.limitBelowOne)
        }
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
            if limit == nil, let budget, let room = await budget.tokensForOneResult() {
                found = try await Self.fittingPage(after: input.cursor, reading: page) { page in
                    try await budget.countTokens(AgentsToolText.searchPage(page.agents, next: page.next)) <= room
                }
            } else {
                found = try await page(limit ?? .max, after: input.cursor)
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

    /// Gives the longest page that fits.
    ///
    /// The first search reads one agent. Each later search continues from the
    /// cursor of that agent. Thus a selection model answers one time, and each
    /// page has the order of that answer.
    ///
    /// - Parameters:
    ///   - cursor: The cursor of the page, or `nil` for the first page.
    ///   - read: Reads a page with a limit, after a cursor.
    ///   - fits: Tells if the text of a page fits.
    /// - Returns: The page. It has one agent when no page fits.
    /// - Throws: The error of `read` or of `fits`.
    private static func fittingPage(
        after cursor: SearchCursor?, reading read: (Int, SearchCursor?) async throws -> Page,
        fits: (Page) async throws -> Bool
    ) async throws -> Page {
        let first = try await read(1, cursor)
        guard let rest = first.next else { return first }
        func extended(by count: Int) async throws -> Page {
            let more = try await read(count, rest)
            return Page(agents: first.agents + more.agents, next: more.next)
        }
        let whole = try await extended(by: .max)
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
