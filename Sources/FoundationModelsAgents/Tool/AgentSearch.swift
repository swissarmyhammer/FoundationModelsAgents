import Foundation
import FoundationModels
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Synchronization

/// One agent of the search index: its id, its description, its body and its
/// metadata.
///
/// The search ranks the short metadata, and the description with the body. The
/// selection model reads only the id and the description. A snippet is the
/// sentence of the description or the body with the most words of the query.
/// The list of the agents tests and pages the same entries (``AgentsPaging``).
struct AgentSearchEntry: SearchableMetadata {
    /// The agent, for a list that shows the agents of its page.
    let definition: AgentDefinition

    /// The copy in the Trash, or `nil` for a live agent. Only a list has a
    /// copy in the Trash: the search index has the live agents only.
    let trashed: TrashedCopy?

    /// The id of the entry in a list and in its cursor: the id of a live
    /// agent, or the id and the trash id of a copy in the Trash. Thus the
    /// page keys each copy apart from the live agent and from each other copy.
    let id: String

    /// The description of the agent, or `nil` when the file has none.
    let description: String?

    /// The body of the file, not rendered.
    let body: String

    /// The frontmatter, the facts and the marketplace of the agent.
    let searchMetadata: SearchMetadata

    /// Makes the entry of an agent.
    ///
    /// - Parameters:
    ///   - definition: An agent of the catalog.
    ///   - catalog: The catalog, which has the effective tags and the dates
    ///     of the file.
    init(_ definition: AgentDefinition, in catalog: AgentCatalog) {
        self.definition = definition
        trashed = nil
        id = definition.id
        description = definition.description
        body = definition.body
        searchMetadata = SearchMetadata(
            definition, tags: catalog.tags(of: definition.id), dates: catalog.fileDates(of: definition.id),
            trashedAt: nil)
    }

    /// Makes the entry of an agent copy in the Trash. Its metadata has the
    /// key `trashed` (`Trash.metadataKey`) true and the time of the trash as
    /// `updated`. Its tags are the tags of its file in the Trash: the facts
    /// entry of the id belongs to the live agent of the id.
    ///
    /// - Parameter copy: The copy in the Trash.
    init(trashed copy: TrashedCopy) {
        definition = AgentDefinition(trashed: copy)
        trashed = copy
        id = "\(copy.id) \(copy.trashID)"
        description = definition.description
        body = definition.body
        searchMetadata = SearchMetadata(
            definition, tags: definition.fileTags, dates: FileDates(of: definition.url), trashedAt: copy.trashedAt)
    }

    /// The line of the entry in `list agents`: the line of the agent, and for
    /// a copy in the Trash, its layer and its trash id after the id.
    var listEntry: AgentsToolDescription.Entry {
        guard let trashed else {
            return AgentsToolDescription.Entry(definition)
        }
        let place = "in the Trash of the \(trashed.layer.rawValue) layer, trash id `\(trashed.trashID)`"
        return AgentsToolDescription.Entry(name: "\(trashed.id) (\(place))", description: description)
    }

    /// Gives the text that the search shows to the selection model: the id,
    /// then the description on the next line.
    ///
    /// - Returns: The text of the entry.
    func renderBlock() -> String {
        [id, description].compactMap(\.self).joined(separator: "\n")
    }

    /// Gives the body, which the search ranks and embeds with the description.
    ///
    /// - Parameter block: The text of ``renderBlock()``. The body is not in it.
    /// - Returns: The body, or `nil` for an agent with no body.
    func renderBody(from block: String) -> String? {
        AgentDefinitionRules.holdsText(body) ? body : nil
    }

    /// Gives the entry of each agent of `catalog`. A search gives only the
    /// agents that its caller can see (``AgentSearch/search(query:limit:cursor:snippet:visible:)``).
    ///
    /// - Parameter catalog: A catalog of the registry.
    /// - Returns: The entries, in catalog order.
    static func entries(of catalog: AgentCatalog) -> [AgentSearchEntry] {
        catalog.definitions.map { AgentSearchEntry($0, in: catalog) }
    }
}

/// Gives the embedding model of a resolved profile to a search index.
///
/// The index embeds through `PooledEmbedding`. The embedding slot of the
/// profile, `LanguageModelProfile.embedding`, has the same `embed(texts:)`
/// call, but it does not conform to that protocol.
struct ProfileEmbedding: PooledEmbedding {
    /// The embedding model of the profile.
    let model: RoutedEmbedder

    /// Embeds each text with the embedding model of the profile.
    ///
    /// - Parameter texts: The texts to embed.
    /// - Returns: One vector for each text, in the order of `texts`.
    /// - Throws: The error of the embedding model.
    func embed(texts: [String]) async throws -> [[Float]] {
        try await model.embed(texts: texts)
    }
}

/// The search over the agents of one registry: the one search of the metadata
/// registry (`MetadataSearcher`), with the query syntax of its `QUERY.md`.
///
/// `search agents` of the tool (also named `find agents`), and `searchAgents` of the
/// endpoint, all use it. The `filter` of `list agents` is a test with the same
/// query syntax, not a search. This package has no query parser and no filter
/// after the search.
///
/// With a selection model, the searcher is in `.auto` mode: the selection
/// model picks among the candidate agents, and the retrieval rank (keywords
/// and the cosine of the embedding) answers when the model fails. With no
/// selection model, the searcher is in `.retrieval` mode.
///
/// Before each search, the index gets the keywords of the current catalog
/// (``AgentSearchIndex``). Thus a search never misses an agent of the catalog,
/// and it does not wait for the embed of that agent. One task also follows
/// `AgentRegistry.onReload`, thus the embed starts at the reload. The task
/// never holds `self`, and holds the index only while it updates it.
/// ``stop()`` cancels the task and waits for its end. The `deinit` cancels it.
///
/// `final class ... Sendable`: each stored property is an immutable `let` of
/// a `Sendable` type, thus the class needs no lock.
final class AgentSearch: Sendable {
    /// The index that answers each search.
    let index: AgentSearchIndex

    /// The task that brings the index up to date at each reload, or `nil` for
    /// a search over one catalog.
    let following: Task<Void, Never>?

    /// Makes the search over the agents of `registry`, and starts to follow
    /// its reloads.
    ///
    /// The init embeds nothing. With an `embedder`, the first search embeds
    /// the seed catalog, and each reload embeds the entries that it changed.
    ///
    /// - Parameters:
    ///   - registry: The registry whose catalogs the search follows.
    ///   - selectionModel: The model that picks among the candidate agents,
    ///     or `nil` for the retrieval rank only.
    ///   - embedder: The embedder of the descriptions and of each query, or
    ///     `nil` for keywords only.
    init(
        registry: AgentRegistry, selectionModel: (any FoundationModels.LanguageModel)?,
        embedder: (any PooledEmbedding)?
    ) {
        let reloads = registry.onReload
        let index = AgentSearchIndex(
            build: registry.currentBuild, selectionModel: selectionModel, embedder: embedder)
        self.index = index
        following = Task { [weak index] in
            for await _ in reloads {
                await index?.update()
            }
        }
    }

    /// Makes a search over the current catalog of a build, with the keyword
    /// rank. The endpoint uses it for a registry with no runner, which has no
    /// model.
    ///
    /// - Parameter build: The build.
    init(build: AgentRegistry.CurrentBuild) {
        index = AgentSearchIndex(build: build, selectionModel: nil, embedder: nil)
        following = nil
    }

    /// Cancels the task that follows the reloads, and waits until it ends.
    /// The wait also ends on a cancel of the caller (``TaskEndWait``). A
    /// later search still reads the current catalog, because each search
    /// updates the index first. A search with no task does nothing.
    func stop() async {
        guard let following else { return }
        await TaskEndWait.cancelAndWait(for: following)
    }

    /// Cancels the task that follows the reloads.
    deinit {
        following?.cancel()
    }

    /// Searches the agents.
    ///
    /// - Parameters:
    ///   - query: The query.
    ///   - filter: The filter: each match passes each of its terms. The
    ///     default is `nil`: no filter.
    ///   - limit: The most agents of the page.
    ///   - cursor: The cursor of the page before, or `nil` for the first page.
    ///   - snippet: The form of the snippets, or `nil` for no snippets.
    ///   - visible: Tells if the caller can see the agent with an id.
    /// - Returns: The page.
    /// - Throws: `SearchCursorMismatch` for a cursor of a different query,
    ///   `SearchQueryError` for a query or a filter that asks for the Trash, a
    ///   cancellation, or the error of the embedder.
    func search(
        query: SearchQuery, filter: SearchQuery? = nil, limit: Int, cursor: SearchCursor? = nil,
        snippet: SearchSnippet.Form? = nil, visible: @escaping @Sendable (String) -> Bool
    ) async throws -> SearchPage<AgentSearchEntry> {
        await index.update()
        return try await index.searcher.search(
            query: query, filter: filter, limit: limit, snippet: snippet, cursor: cursor, visible: visible)
    }

    /// Gives one page of the standard search of the agents: the query
    /// `searchAgents` of the endpoint.
    ///
    /// - Parameters:
    ///   - input: The query and the filter.
    ///   - first: The most agents of the page, or `nil` for
    ///     `ListPaging.defaultSize`.
    ///   - after: The cursor of the page before, or `nil` for the first page.
    ///   - visible: Tells if the caller can see the agent with an id.
    /// - Returns: The page of the hits, best first.
    /// - Throws: The errors of ``AgentSearchInput/page(of:first:after:list:visible:)``.
    func searchPage(
        _ input: AgentSearchInput, first: Int?, after: String?, visible: @escaping @Sendable (String) -> Bool
    ) async throws -> Page<SearchHit<AgentSearchEntry>> {
        await index.update()
        return try await input.page(
            of: index.searcher, first: first, after: after, list: AgentsPaging.agentsSearchList, visible: visible)
    }
}

/// The searcher of the metadata registry, and the number of the build that its
/// keyword index has.
final class AgentSearchIndex: Sendable {
    /// The searcher.
    let searcher: MetadataSearcher<AgentSearchEntry>

    /// The current build of the registry.
    private let build: AgentRegistry.CurrentBuild

    /// The number of the build of the keyword index.
    private let indexedNumber: Mutex<Int>

    /// Makes the index of the current catalog.
    ///
    /// - Parameters:
    ///   - build: The current build of the registry.
    ///   - selectionModel: The selection model, or `nil` for none.
    ///   - embedder: The embedder, or `nil` for keywords only.
    init(
        build: AgentRegistry.CurrentBuild, selectionModel: (any FoundationModels.LanguageModel)?,
        embedder: (any PooledEmbedding)?
    ) {
        let (number, catalog) = build.numberedCatalog()
        self.build = build
        indexedNumber = Mutex(number)
        searcher = MetadataSearcher(
            index: MetadataIndex(items: AgentSearchEntry.entries(of: catalog)),
            mode: selectionModel == nil ? .retrieval : .auto, embedder: embedder,
            selection: selectionModel.map { SelectionConfig(model: $0) }, nouns: AgentsAliases.agent.plural)
    }

    /// Brings the keyword index to the current catalog. Each search that starts
    /// after this call has the new catalog. The call does not wait for the
    /// embed (the promise of `MetadataSearcher.update(items:)`).
    func update() async {
        await update(searcher)
    }

    /// Updates the searcher on its actor, thus an older catalog does not replace
    /// a newer one.
    ///
    /// - Parameter searcher: The searcher.
    private func update(_ searcher: isolated MetadataSearcher<AgentSearchEntry>) async {
        let (number, catalog) = build.numberedCatalog()
        guard number > indexedNumber.withLock(\.self) else { return }
        await searcher.update(items: AgentSearchEntry.entries(of: catalog))
        indexedNumber.withLock { $0 = max($0, number) }
    }
}

/// The refusals of a search of the tool and of the endpoint. They are the
/// errors of the metadata registry and of Extras, with the code that is the
/// same for each noun of the catalog contract: `SearchQueryError`
/// (`INVALID_QUERY`) for a query or a filter that does not parse or that asks
/// for the Trash, and `PageError.invalidCursor` (`INVALID_CURSOR`) for a
/// cursor that is not a cursor of the search.
enum AgentSearchRefusal {
    /// Each code of a refusal of a search, for rule 8 of EXTRAS-9.
    static let codes = [SearchQueryError.code, PageError.invalidCursor.code]

    /// Gives the refusal of a search that asks for the Trash: the Trash is a
    /// list, and the list of the noun is in GraphQL only, thus the
    /// correction names the `list` field of the group
    /// (`Trash.searchCorrective(group:)` of Extras). The person text names no
    /// operation and no field (`Trash.searchMessage`).
    ///
    /// - Parameter group: The GraphQL group of the noun, for example
    ///   `agents`.
    /// - Returns: The refusal, with the code `INVALID_QUERY` of a search.
    static func trashIsAList(group: String) -> AgentsToolRefusal {
        AgentsToolRefusal(
            code: SearchQueryError.code,
            texts: TwoPartText(message: Trash.searchMessage, correction: Trash.searchCorrective(group: group)))
    }

    /// Gives the corrective of the tool for an error of a search.
    ///
    /// - Parameters:
    ///   - error: The error of the search.
    ///   - group: The GraphQL group of the noun of the search, for the
    ///     refusal of a search that asks for the Trash
    ///     (``trashIsAList(group:)``).
    /// - Returns: The `toolAnswer` of a refusal of the search, or `nil` for
    ///   an error that is not a refusal. `SearchCursorMismatch` of a search
    ///   with no page form gives the answer of `PageError.invalidCursor`.
    static func corrective(of error: any Error, group: String) -> String? {
        switch error {
        case let error as SearchQueryError:
            if case .trashIsAList = error.problem {
                trashIsAList(group: group).toolAnswer
            } else {
                error.toolAnswer
            }
        case let error as PageError: error.toolAnswer
        case is SearchCursorMismatch: PageError.invalidCursor.toolAnswer
        default: nil
        }
    }

    /// Gives the answer of the tool for an error of a search: the corrective
    /// of a refusal (``corrective(of:group:)``). The `agents` tool and the
    /// `schedules` tool use it, thus one rule maps a refusal.
    ///
    /// - Parameters:
    ///   - error: The error of the search.
    ///   - group: The GraphQL group of the noun of the search.
    /// - Returns: The corrective answer.
    /// - Throws: `error` again when it is not a refusal of the search.
    static func answer(of error: any Error, group: String) throws -> AgentsToolAnswer {
        guard let corrective = corrective(of: error, group: group) else { throw error }
        return .corrective(corrective)
    }
}

/// The text of one search, after the check of its query, its filter and its
/// cursor. The tool and the endpoint read their text here, thus they accept
/// the same queries. The searcher refuses a query or a filter that asks for
/// the Trash, because it has the plural of its noun.
struct AgentSearchInput: Sendable {
    /// The query.
    let query: SearchQuery

    /// The filter: a query whose terms each match must pass, with no effect
    /// on the order. `nil` for no filter.
    let filter: SearchQuery?

    /// The cursor of the page, or `nil` for the first page.
    let cursor: SearchCursor?

    /// Reads the text of a search.
    ///
    /// - Parameters:
    ///   - query: The text of the query. The metadata registry parses it.
    ///   - filter: The text of the filter, in the syntax of the query. `nil`
    ///     or a blank text is no filter. The default is `nil`.
    ///   - cursor: The text of the cursor. `nil` or a blank text is the first
    ///     page.
    /// - Throws: `SearchQueryError` for a query or a filter that does not
    ///   parse, and `PageError.invalidCursor` for a text that is not a cursor.
    init(query: String, filter: String? = nil, cursor: String?) throws {
        self.query = try SearchQuery(parsing: query, timeZone: .current)
        if let filter, AgentDefinitionRules.holdsText(filter) {
            self.filter = try SearchQuery(parsing: filter, timeZone: .current)
        } else {
            self.filter = nil
        }
        guard let cursor, AgentDefinitionRules.holdsText(cursor) else {
            self.cursor = nil
            return
        }
        guard let place = SearchCursor(cursor) else {
            throw PageError.invalidCursor
        }
        self.cursor = place
    }

    /// Gives one page of the standard search of a noun with this query and
    /// this filter: `searchPage` of the metadata registry, the one form of
    /// the `search` field of each noun. The cursor of this input is not
    /// read: `after` is the cursor.
    ///
    /// - Parameters:
    ///   - searcher: The searcher of the noun.
    ///   - first: The most hits of the page, or `nil` for
    ///     `ListPaging.defaultSize`.
    ///   - after: The cursor of the page before, or `nil` for the first page.
    ///   - list: The identity of the list of the search.
    ///   - visible: Tells if the caller can see the item with an id, or `nil`
    ///     when the caller can see each item. The default is `nil`.
    /// - Returns: The page of the hits, best first, with the total.
    /// - Throws: The errors of `searchPage`: `PageError` for a `first` below
    ///   one and for a cursor that is not a cursor of this search,
    ///   `SearchQueryError` for a query that asks for the Trash, a
    ///   cancellation, or the error of the embedder.
    func page<Entry>(
        of searcher: MetadataSearcher<Entry>, first: Int?, after: String?, list: PageList,
        visible: (@Sendable (String) -> Bool)? = nil
    ) async throws -> Page<SearchHit<Entry>> {
        try await searcher.searchPage(
            query: query, filter: filter, first: first, after: after, list: list, visible: visible)
    }
}
