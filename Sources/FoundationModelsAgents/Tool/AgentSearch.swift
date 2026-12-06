import Foundation
import FoundationModels
import FoundationModelsRouter
import FoundationModelsSkills

/// One agent of the search index: its id, its description and its metadata.
///
/// The search ranks the id and the description, and the selection model reads
/// them. The entry holds no body, thus a search never shows the system prompt
/// of an agent.
struct AgentSearchEntry: SearchableMetadata {
    /// The id of the agent.
    let id: String

    /// The description of the agent, or `nil` when the file has none.
    let description: String?

    /// The frontmatter, the facts and the marketplace of the agent.
    let searchMetadata: SearchMetadata

    /// Makes the entry of an agent.
    ///
    /// - Parameters:
    ///   - definition: An agent of the catalog.
    ///   - catalog: The catalog, which has the dates of the file.
    init(_ definition: AgentDefinition, in catalog: AgentCatalog) {
        id = definition.id
        description = definition.description
        searchMetadata = SearchMetadata(definition, dates: catalog.fileDates(of: definition.id))
    }

    /// Gives the text that the search ranks, embeds, and shows to the
    /// selection model: the id, then the description on the next line.
    ///
    /// - Returns: The text of the entry.
    func renderBlock() -> String {
        [id, description].compactMap(\.self).joined(separator: "\n")
    }

    /// Gives the entry of each agent of `catalog`. A search gives only the
    /// agents that its caller can see (``AgentSearch/search(query:limit:cursor:snippetLength:visible:)``).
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
/// `find agents`, `search agents` and the `filter` of `list agents` of the
/// tool, and `searchAgents` of the endpoint, all use it. This package has no
/// query parser and no filter after the search.
///
/// With a selection model, the searcher is in `.auto` mode: the selection
/// model picks among the candidate agents, and the retrieval rank (keywords
/// and the cosine of the embedding) answers when the model fails. With no
/// selection model, the searcher is in `.retrieval` mode.
///
/// The init over a registry subscribes to `AgentRegistry.onReload` first, then
/// reads the seed catalog. Thus no catalog of a reload between the two reads
/// is lost. One task follows the subscription, and gives each new catalog to
/// the searcher. The task holds the stream and the searcher, and never `self`.
/// The `deinit` cancels it.
///
/// `final class ... Sendable`: each stored property is an immutable `let` of
/// a `Sendable` type, thus the class needs no lock.
final class AgentSearch: Sendable {
    /// The searcher that answers each search.
    private let searcher: MetadataSearcher<AgentSearchEntry>

    /// The task that gives each catalog of `onReload` to the searcher, or
    /// `nil` for a search over one catalog.
    private let following: Task<Void, Never>?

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
        let searcher = MetadataSearcher(
            index: MetadataIndex(items: AgentSearchEntry.entries(of: registry.catalog())),
            mode: selectionModel == nil ? .retrieval : .auto, embedder: embedder,
            selection: selectionModel.map { SelectionConfig(model: $0) })
        self.searcher = searcher
        following = Task {
            for await catalog in reloads {
                await searcher.update(items: AgentSearchEntry.entries(of: catalog))
            }
        }
    }

    /// Makes a search over one catalog, with the keyword rank. The endpoint
    /// uses it for a registry with no runner, which has no model.
    ///
    /// - Parameter catalog: The catalog.
    init(catalog: AgentCatalog) {
        searcher = MetadataSearcher(
            index: MetadataIndex(items: AgentSearchEntry.entries(of: catalog)), mode: .retrieval)
        following = nil
    }

    /// Cancels the task that follows the reloads.
    deinit {
        following?.cancel()
    }

    /// Searches the agents.
    ///
    /// - Parameters:
    ///   - query: The query.
    ///   - limit: The most agents of the page.
    ///   - cursor: The cursor of the page before, or `nil` for the first page.
    ///   - snippetLength: The most characters of a snippet, or `nil` for no
    ///     snippets.
    ///   - visible: Tells if the caller can see the agent with an id.
    /// - Returns: The page.
    /// - Throws: `SearchCursorMismatch` for a cursor of a different query, a
    ///   cancellation, or the error of the embedder.
    func search(
        query: SearchQuery, limit: Int, cursor: SearchCursor? = nil, snippetLength: Int? = nil,
        visible: @escaping @Sendable (String) -> Bool
    ) async throws -> SearchPage<AgentSearchEntry> {
        try await searcher.search(
            query: query, limit: limit, snippetLength: snippetLength, cursor: cursor, visible: visible)
    }
}

/// The text of one search, after the check of its query and its cursor. The
/// tool and the endpoint read their text here, thus they accept the same
/// queries.
struct AgentSearchInput: Sendable {
    /// Why a search cannot start.
    struct Problem: Error, Equatable {
        /// What is wrong, and how to correct it.
        let message: String
    }

    /// The message for a cursor that is not a cursor of the query.
    static let wrongCursor = "The cursor is not a cursor of this query. Leave it out to get the first page."

    /// The query.
    let query: SearchQuery

    /// The cursor of the page, or `nil` for the first page.
    let cursor: SearchCursor?

    /// Reads the text of a search.
    ///
    /// - Parameters:
    ///   - query: The text of the query. The metadata registry parses it.
    ///   - cursor: The text of the cursor. `nil` or a blank text is the first
    ///     page.
    /// - Throws: ``Problem``.
    init(query: String, cursor: String?) throws(Problem) {
        do {
            self.query = try SearchQuery(parsing: query, timeZone: .current)
        } catch {
            throw Problem(message: error.localizedDescription)
        }
        guard let cursor, AgentDefinitionRules.holdsText(cursor) else {
            self.cursor = nil
            return
        }
        guard let place = SearchCursor(cursor) else {
            throw Problem(message: Self.wrongCursor)
        }
        self.cursor = place
    }
}
