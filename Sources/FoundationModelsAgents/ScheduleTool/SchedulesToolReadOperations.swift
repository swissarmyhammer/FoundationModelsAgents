import FoundationModels
import FoundationModelsExtras
import FoundationModelsSkills
import Operations

/// Lists the schedules, one page at a time (`list schedules`).
@Generable
@Operation(
    verb: "list", noun: "schedules",
    description: "List each schedule with its state on this Mac, also each schedule file that did not load. filter: \"is:trashed\" lists the Trash.",
    isReadOnly: true, facts: [.read], exposure: .graphQL)
struct SchedulesList {
    /// The query that each schedule of the list must pass, or `nil` for each
    /// schedule.
    @Guide(description: AgentsToolGuides.filter)
    var filter: String?

    /// The most schedules of the page, or `nil` for `ListPaging.defaultSize`.
    @Guide(description: AgentsToolGuides.limit)
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page.
    @Guide(description: AgentsToolGuides.cursor)
    var cursor: String?
}

extension SchedulesList {
    /// Gives one page of the schedules: one line for each schedule with its
    /// state on this Mac and the Mac that fires it, one line for each schedule
    /// file that did not load, with its reason, and the cursor of the next
    /// page while more schedules follow. A filter with `is:trashed` lists the
    /// schedule copies in the Trash (``AgentsPaging/trashListPage(of:filter:request:list:)``,
    /// the list of the agents too).
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The page, or the text that there is no schedule or no
    ///   match. The corrective of a page error, of a filter that does not
    ///   parse, or of a Trash folder that cannot be read.
    /// - Throws: A cancellation, or the error of the token counter.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        try await AgentsToolPage.answer(limit: limit, cursor: cursor) { request in
            try await context.listAnswer(filter: filter, request: request)
        }
    }
}

extension SchedulesToolContext {
    /// Gives the answer of `list schedules` for one page.
    ///
    /// - Parameters:
    ///   - filter: The text of the query, or `nil` for each schedule.
    ///   - request: The size and the cursor of the page.
    /// - Returns: The answer.
    /// - Throws: `SearchQueryError`, `PageError`, a cancellation, or the error
    ///   of the token counter.
    func listAnswer(filter: String?, request: PageRequest) async throws -> AgentsToolAnswer {
        let hasFilter = filter.map(AgentDefinitionRules.holdsText) ?? false
        if hasFilter {
            try await registry.currentBuild.progress.wait()
        }
        let entries: [ScheduleListEntry]
        do {
            entries = try await listEntries(of: catalog)
        } catch {
            return .corrective(error.toolAnswer)
        }
        let page = try AgentsPaging.trashListPage(
            of: entries, filter: filter, request: request, list: AgentsPaging.schedulesList)
        if page.items.isEmpty, request.after == nil {
            guard let filter, hasFilter else {
                return .success(SchedulesToolText.noSchedules)
            }
            return .success(
                AgentsToolText.naming(
                    try AgentsPaging.unknownKeys(of: filter, in: entries), noun: SchedulesToolText.noun,
                    after: SchedulesToolText.noMatchingSchedules))
        }
        return .success(try await SchedulesToolText.page(page, hasFilter: hasFilter))
    }
}

/// Shows one schedule (`show schedule`).
@Generable
@Operation(
    verb: "show", noun: "schedule",
    description: "Show one schedule: its file, its state on this Mac, its diagnostics and its prompt.",
    isReadOnly: true, facts: [.read], exposure: .graphQL)
struct SchedulesShow {
    /// The id of the schedule.
    @Guide(description: SchedulesToolGuides.id)
    var id: String
}

extension SchedulesShow {
    /// Gives the fields and the state of the schedule.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The fields.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        if let corrective = AgentsToolText.blankIDCorrective(id) {
            return corrective
        }
        guard let view = await context.view(of: id) else {
            return context.missing(id)
        }
        return .success(SchedulesToolText.details(of: view, in: context.catalog))
    }
}

/// Searches the schedules (`search schedules`, alias `find`).
@Generable
@Operation(
    verb: "search", noun: "schedules",
    description: "Search the schedules with a query. You get one page, the best matches first, and the cursor of the next page.",
    isReadOnly: true, facts: [.read], exposure: .graphQL)
struct SchedulesSearch {
    /// The text of the query.
    @Guide(description: SchedulesToolGuides.query)
    var query: String

    /// The most schedules of the page, or `nil` for `ListPaging.defaultSize`.
    @Guide(description: AgentsToolGuides.limit)
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page.
    @Guide(description: AgentsToolGuides.cursor)
    var cursor: String?
}

extension SchedulesSearch {
    /// Gives one page of the search: the one search of the metadata registry
    /// (`MetadataSearcher`, in the keyword rank) over the schedules that
    /// loaded, made from the catalog of the call. The Trash is not in the
    /// search: a query that names `trashed` gives the corrective of the Trash
    /// (``AgentSearchRefusal/trashIsAList(group:)``, with the group
    /// `schedules`).
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The lines of the page, best first, and the cursor of the
    ///   next page; or the text that no schedule matches. A corrective for a
    ///   blank query, a query or a cursor that is not valid, or a page size
    ///   below one.
    /// - Throws: A cancellation, or the error of the token counter.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        guard AgentDefinitionRules.holdsText(query) else {
            return .corrective(SchedulesToolText.blankQuery.toolAnswer)
        }
        return try await AgentsToolPage.answer(limit: limit, cursor: nil) { request in
            try await context.searchAnswer(query: query, size: request.size, cursor: cursor)
        }
    }
}

extension SchedulesToolContext {
    /// Gives one page of a search of the schedules.
    ///
    /// - Parameters:
    ///   - query: The text of the query. It holds text.
    ///   - filter: The text of the filter, or `nil` for no filter. Each match
    ///     passes each of its terms. The default is `nil`.
    ///   - size: The most schedules of the page.
    ///   - cursor: The text of the cursor, or `nil` for the first page.
    /// - Returns: The answer, or the corrective of the query or the cursor.
    /// - Throws: A cancellation, or the error of the token counter.
    func searchAnswer(query: String, size: Int, cursor: String?) async throws -> AgentsToolAnswer {
        let result: ScheduleSearchResult
        do {
            result = try await search(query: query, size: size, cursor: cursor)
        } catch {
            return try AgentSearchRefusal.answer(of: error, group: GroupCorrection.schedules)
        }
        guard !result.found.isEmpty else {
            return .success(
                AgentsToolText.naming(
                    result.unknownKeys, noun: SchedulesToolText.noun, after: SchedulesToolText.noMatchingSchedules))
        }
        return .success(try await SchedulesToolText.searchPage(result.found, next: result.next))
    }

    /// Gives one page of a search of the schedules: the one search of the
    /// metadata registry (`MetadataSearcher`, in the keyword rank) over the
    /// schedules that loaded, made from the catalog of the call. The search
    /// of the tool and of the endpoint.
    ///
    /// - Parameters:
    ///   - query: The text of the query. It holds text.
    ///   - filter: The text of the filter, or `nil` for no filter. Each match
    ///     passes each of its terms. The default is `nil`.
    ///   - size: The most schedules of the page.
    ///   - cursor: The text of the cursor, or `nil` for the first page.
    /// - Returns: The schedules of the page, best first, the cursor of the
    ///   next page, and the keys of the query that no schedule has.
    /// - Throws: `SearchQueryError` for a query that does not parse or that
    ///   asks for the Trash, `PageError.invalidCursor` for a text that is not
    ///   a cursor, `SearchCursorMismatch` for a cursor of another search; a
    ///   cancellation.
    func search(query: String, filter: String? = nil, size: Int, cursor: String?) async throws -> ScheduleSearchResult {
        let (searcher, input) = try await searcher(query: query, filter: filter, cursor: cursor)
        let page = try await searcher.search(
            query: input.query, filter: input.filter, limit: size, snippet: nil, cursor: input.cursor)
        return ScheduleSearchResult(
            found: page.hits.map(\.item), next: page.next, unknownKeys: page.unknownKeys, total: page.total)
    }

    /// Gives one page of the standard search of the schedules: the query
    /// `searchSchedules` of the endpoint. The order and the schedules are
    /// those of ``search(query:filter:size:cursor:)``.
    ///
    /// - Parameters:
    ///   - query: The text of the query. It holds text.
    ///   - filter: The text of the filter, or `nil` for no filter. Each match
    ///     passes each of its terms.
    ///   - first: The most schedules of the page, or `nil` for
    ///     `ListPaging.defaultSize`.
    ///   - after: The cursor of the page before, or `nil` for the first page.
    /// - Returns: The page of the hits, best first, with the total.
    /// - Throws: `SearchQueryError` for a query that does not parse, that is
    ///   blank or that asks for the Trash (`INVALID_QUERY`). `PageError` for
    ///   a `first` below one and for a cursor that is not a cursor of this
    ///   search. A cancellation.
    func searchPage(
        query: String, filter: String?, first: Int?, after: String?
    ) async throws -> Page<SearchHit<ScheduleListEntry>> {
        let (searcher, input) = try await searcher(query: query, filter: filter, cursor: nil)
        return try await input.page(of: searcher, first: first, after: after, list: AgentsPaging.schedulesSearchList)
    }

    /// Makes the searcher over the schedules that loaded, after each reload
    /// in progress, and reads the text of the search.
    ///
    /// - Parameters:
    ///   - query: The text of the query.
    ///   - filter: The text of the filter, or `nil` for no filter.
    ///   - cursor: The text of the cursor, or `nil` for the first page.
    /// - Returns: The searcher, in the keyword rank, and the search.
    /// - Throws: `SearchQueryError` for a query that does not parse,
    ///   `PageError.invalidCursor` for a text that is not a cursor; a
    ///   cancellation.
    private func searcher(
        query: String, filter: String?, cursor: String?
    ) async throws -> (MetadataSearcher<ScheduleListEntry>, AgentSearchInput) {
        try await registry.currentBuild.progress.wait()
        let input = try AgentSearchInput(query: query, filter: filter, cursor: cursor)
        let entries = await liveEntries(of: catalog)
        return (MetadataSearcher(items: entries, mode: .retrieval, nouns: SchedulesAliases.schedule.plural), input)
    }
}

/// One page of a search of the schedules.
struct ScheduleSearchResult {
    /// The schedules of the page, best first.
    let found: [ScheduleListEntry]

    /// The cursor of the next page, or `nil` on the last page.
    let next: SearchCursor?

    /// The keys of the query that no schedule has.
    let unknownKeys: [String]

    /// The count of the matches of this page and of each page after it
    /// (`SearchPage.total` of the metadata registry).
    let total: Int
}

/// Lists the diagnostics of the schedule files (`list diagnostics`).
@Generable
@Operation(
    verb: "list", noun: "diagnostics",
    description: "List each problem of the schedule files, with its severity, its schedule and its file. You get one page, and the cursor of the next page.",
    isReadOnly: true, facts: [.read], exposure: .graphQL)
struct SchedulesListDiagnostics {
    /// The most diagnostics of the page, or `nil` for
    /// `ListPaging.defaultSize`.
    @Guide(description: AgentsToolGuides.limit)
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page.
    @Guide(description: AgentsToolGuides.cursor)
    var cursor: String?
}

extension SchedulesListDiagnostics {
    /// Gives one page of the diagnostics of the schedule files, also of a
    /// file that did not load, in the one form of a list of diagnostics
    /// (``AgentsToolText/diagnosticsPage(_:listing:in:)``).
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: One line for each diagnostic of the page, then the cursor
    ///   of the next page while more diagnostics follow, or the text that
    ///   there is none. The corrective of a page error.
    /// - Throws: The error of the token counter of the host.
    func execute(in context: SchedulesToolContext) async throws -> AgentsToolAnswer {
        let diagnostics = context.catalog.diagnostics.map(CatalogDiagnostic.init(_:))
        return try await AgentsToolPage.answer(limit: limit, cursor: cursor) { request in
            let page = try CatalogDiagnostic.page(of: diagnostics, request: request)
            return .success(
                try await AgentsToolText.diagnosticsPage(
                    page, listing: .schedules, in: ToolContext.current?.modelTextBudget))
        }
    }
}

extension AgentsToolText.DiagnosticsListing {
    /// The list of the diagnostics of the schedules.
    static let schedules = Self(
        noun: SchedulesToolText.noun, op: SchedulesListDiagnostics.opString, showOp: SchedulesShow.opString)
}
