import Foundation
import FoundationModels
import FoundationModelsExtras
import FoundationModelsSkills
import GraphQL
import Synchronization
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins `search agents` of the tool and `searchAgents` of the endpoint: the
/// one search of the metadata registry over the metadata of the agents.
@Suite("search agents")
struct SearchAgentsTests {
    // MARK: - Constants

    /// The op string of the operation.
    private static let searchOp = "search agents"

    /// The query of the endpoint.
    private static let document = """
        query ($query: String!, $first: Int!, $after: String) {
          searchAgents(query: $query, first: $first, after: $after) {
            items { item { id } snippets } nextCursor unknownKeys } }
        """

    /// The levels of a deep query: far more than a recursive parser can
    /// take, the number of the case of the metadata registry (48e17f3).
    private static let deepLevels = 10_000

    /// A limit above the count of the agents of the layer.
    private static let largeLimit = 100

    /// The agents of the layer: the frontmatter lines after `name`, by id.
    private static let agents = [
        "alpha": "description: Reviews the login code.\ntags: [security, review]\nmodel: flash\ntools: Read, Grep\ncreated: 2026-01-10\nupdated: 2026-02-10",
        "beta": "description: Writes the login tests.\ntags: testing\nmodel: standard\ncreated: 2026-03-10\nupdated: 2026-04-10",
        "gamma": "description: Code for the login screen.\nmetadata:\n  author: me\n  tags: [screen, login-ui]\nupdated: 2026-06-10",
        "delta": "description: Reviews old login code.\ntags: old, unused\nenabled: false\nupdated: 2026-05-10"
    ]

    /// Each query with the ids that it gives, as a set.
    static let queries: [(String, Set<String>)] = [
        ("\"login code\"", ["alpha", "delta"]),
        ("\"login code\" -old", ["alpha"]),
        ("#security", ["alpha"]),
        ("#security || #testing", ["alpha", "beta"]),
        ("#screen", ["gamma"]),
        ("tags:login-ui", ["gamma"]),
        ("#unused", []),
        ("tags:\"old, unused\"", ["delta"]),
        ("model:flash", ["alpha"]),
        ("tools:Grep", ["alpha"]),
        ("metadata.author:me", ["gamma"]),
        ("^beta", ["beta"]),
        ("name:gamma", ["gamma"]),
        ("layer:project", ["alpha", "beta", "gamma", "delta"]),
        ("not:enabled", ["delta"]),
        ("\"login code\" enabled:true", ["alpha"]),
        ("updated:2026-04-01..2026-05-31", ["beta", "delta"]),
        ("created:2026-01-10", ["alpha"]),
        ("after:2026-06-01", ["gamma"])
    ]

    // MARK: - Support

    /// The tool and the endpoint over one layer.
    private struct Setup {
        /// The tool harness.
        let harness: AgentsToolHarness

        /// The layer of the agents.
        let layer: TemporaryLayer

        /// Deletes the files.
        func delete() {
            try? harness.delete()
            try? layer.delete()
        }

        /// Calls `search agents`.
        ///
        /// - Parameters:
        ///   - query: The query.
        ///   - limit: The limit, or `nil` for none.
        ///   - cursor: The cursor, or `nil` for none.
        /// - Returns: The answer.
        func search(_ query: String, limit: Int? = nil, cursor: String? = nil) async throws -> String {
            var fields: [(String, any ConvertibleToGeneratedContent)] = [("op", searchOp), ("query", query)]
            if let limit { fields.append(("limit", limit)) }
            if let cursor { fields.append(("cursor", cursor)) }
            return try await harness.tool.call(
                arguments: GeneratedContent(properties: fields, uniquingKeysWith: { _, last in last }))
        }

        /// Sends `searchAgents`.
        ///
        /// - Parameters:
        ///   - query: The query.
        ///   - first: The size of the page.
        ///   - after: The cursor, or `nil` for none.
        /// - Returns: The response as a JSON object.
        func send(_ query: String, first: Int = largeLimit, after: String? = nil) async throws -> [String: Any] {
            var variables: [String: Map] = ["query": .string(query), "first": .int(first)]
            variables["after"] = after.map(Map.string)
            let text = try await harness.runHarness.registry.agentsGraph().execute(
                query: document, variables: variables, operationName: nil, viewer: nil)
            return try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        }

        /// Sends `searchAgents`, and gives its page.
        ///
        /// - Returns: The ids, the snippets, the cursor and the unknown keys.
        func page(
            _ query: String, first: Int = largeLimit, after: String? = nil
        ) async throws -> (ids: [String], snippets: [[String]], next: String?, unknownKeys: [String]) {
            let response = try await send(query, first: first, after: after)
            let data = try #require(response["data"] as? [String: Any], "\(response)")
            let page = try #require(data["searchAgents"] as? [String: Any], "\(response)")
            let items = try #require(page["items"] as? [[String: Any]])
            return (
                items.compactMap { ($0["item"] as? [String: Any])?["id"] as? String },
                items.compactMap { $0["snippets"] as? [String] }, page["nextCursor"] as? String,
                try #require(page["unknownKeys"] as? [String])
            )
        }
    }

    /// Makes the layer and the harness.
    ///
    /// - Returns: The setup. The test deletes it.
    private static func makeSetup() async throws -> Setup {
        let files = agents.map { id, lines in
            (AgentDocumentPath.of(id), "---\nname: \(id)\n\(lines)\n---\nDo the work.\n")
        }
        let layer = try TemporaryLayer.make(holding: Dictionary(uniqueKeysWithValues: files))
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer], watchService: nil))
        return Setup(harness: harness, layer: layer)
    }

    /// The ids of the agent lines of an answer, in order.
    ///
    /// - Parameter answer: The answer of the tool.
    /// - Returns: The ids.
    private static func ids(in answer: String) -> [String] {
        answer.split(separator: "\n").filter { $0.hasPrefix("- ") }.map { line in
            String(line.dropFirst(2).prefix { $0.isLetter || $0.isNumber || $0 == "-" })
        }
    }

    /// The cursor of an answer, or `nil` on the last page.
    ///
    /// - Parameter answer: The answer of the tool.
    /// - Returns: The cursor.
    private static func cursor(in answer: String) -> String? {
        let prefix = "nextCursor: "
        return answer.split(separator: "\n").first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }

    // MARK: - The query

    @Test("the tool and the endpoint give the same agents for the same query", arguments: queries)
    func theTwoSidesGiveTheSameAgents(query: String, expected: Set<String>) async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let answer = try await setup.search(query)
        let page = try await setup.page(query)

        #expect(Set(page.ids) == expected)
        #expect(Self.ids(in: answer) == page.ids)
        #expect(page.next == nil)
    }

    @Test(
        "the filter of list agents keeps only the agents that pass each term, in catalog order, also with an embedder",
        arguments: [
            ("tests", ["beta"]), ("reviews old", ["delta"]), ("reviews", ["alpha", "delta"]),
            ("#testing || #security", ["alpha", "beta"]), ("color:green", [])
        ] as [(String, [String])])
    func theFilterIsATest(filter: String, expected: [String]) async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }
        let search = await setup.harness.runner.agentSearch
        await search.index.update()
        _ = try await setup.search("login")
        await search.index.searcher.waitForEmbeddings()

        let answer = try await setup.harness.perform("list agents", ["filter": filter])

        #expect(Self.ids(in: answer) == expected, "\(answer)")
    }

    @Test(
        "a deep query gives a result or INVALID_QUERY on each path, and does not stop the process",
        arguments: [String(repeating: "(", count: deepLevels), String(repeating: "(", count: deepLevels) + "login"
            + String(repeating: ")", count: deepLevels)])
    func aDeepQueryDoesNotStopTheProcess(query: String) async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let searched = try await setup.search(query)
        let listed = try await setup.harness.perform("list agents", ["filter": query])
        let response = try await setup.send(query)

        for answer in [searched, listed] {
            #expect(ToolErrorAnswer(answer)?.code == "INVALID_QUERY" || answer.hasPrefix("- "), "\(answer.prefix(200))")
        }
        let errors = response["errors"] as? [[String: Any]]
        let data = response["data"] as? [String: Any]
        #expect(errors?.isEmpty == false || data?["searchAgents"] is [String: Any], "\(response)")
    }

    @Test("the filter of searchAgents keeps only the matches that pass it")
    func theFilterOfTheSearchIsATest() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let text = try await setup.harness.runHarness.registry.agentsGraph().execute(
            query: #"{ searchAgents(query: "\"login code\"", filter: "-old") { items { item { id } } } }"#,
            variables: [:], operationName: nil, viewer: nil)
        let reply = try GraphQLReply(text)
        let ids = try reply.pageItems("searchAgents").map { ($0["item"] as? [String: Any])?["id"] as? String }

        #expect(ids == ["alpha"], "\(text)")
    }

    @Test("a search page gives one row of the noun agent for each item, in the same order, with the total")
    func aSearchPageGivesTheRows() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let text = try await setup.harness.runHarness.registry.agentsGraph().execute(
            query: ##"{ searchAgents(query: "#security || #testing") { items { item { id } } rows { id noun title matchedKeys } total } }"##,
            variables: [:], operationName: nil, viewer: nil)
        let reply = try GraphQLReply(text)
        let page = try reply.object("searchAgents")
        let rows = try #require(page["rows"] as? [[String: Any]], "\(text)")
        let ids = try reply.pageItems("searchAgents").compactMap { ($0["item"] as? [String: Any])?["id"] as? String }

        #expect(Set(ids) == ["alpha", "beta"], "\(text)")
        #expect(rows.map { [$0["id"] as? String, $0["noun"] as? String, $0["title"] as? String] }
            == ids.map { [$0, AgentsAliases.agent.singular, $0] }, "\(text)")
        #expect(rows.map { $0["matchedKeys"] as? [String] } == ids.map { _ in [SearchMetadata.Key.tags] }, "\(text)")
        #expect(page["total"] as? Int == ids.count, "\(text)")
    }

    @Test("a blank filter of list agents is the same as no filter", arguments: ["", " \n"])
    func aBlankFilterIsNoFilter(filter: String) async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let answer = try await setup.harness.perform("list agents", ["filter": filter])

        #expect(try await setup.harness.perform("list agents") == answer)
        #expect(Self.ids(in: answer) == ["alpha", "beta", "delta", "gamma"])
    }

    @Test("a filter of list agents that does not parse gives INVALID_QUERY")
    func aWrongFilterIsRefused() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let answer = try await setup.harness.perform("list agents", ["filter": "tests ) code"])

        #expect(ToolErrorAnswer(answer)?.code == "INVALID_QUERY", "\(answer)")
    }

    @Test("find agents is search agents: it also gives an agent that is off")
    func findIsTheSearch() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let answer = try await setup.harness.call("find agents", ["query": "\"login code\""])

        #expect(answer == (try await setup.search("\"login code\"")))
        #expect(Set(Self.ids(in: answer)) == ["alpha", "delta"])
    }

    @Test("an agent with no date in its frontmatter has the dates of its file")
    func theFileGivesTheDates() async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.of("plain"): AgentFolderFixture.agentText(name: "plain")
        ])
        defer { try? layer.delete() }
        let url = layer.layer.root.appendingPathComponent(AgentDocumentPath.of("plain"))
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes(
            [.creationDate: date, .modificationDate: date], ofItemAtPath: url.path)
        let registry = AgentRegistry(layers: [layer.layer], watchService: nil)
        try await registry.load()

        let entry = try #require(AgentSearchEntry.entries(of: registry.catalog()).first)

        #expect(entry.searchMetadata["created"] == [.date(date)])
        #expect(entry.searchMetadata["updated"] == [.date(date)])
    }

    @Test("a search with no runner uses the keyword rank of the catalog")
    func theEndpointSearchesWithNoRunner() async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.of("plain"): AgentFolderFixture.agentText(name: "plain", description: "Reads the maps.")
        ])
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.layer], watchService: nil)
        try await registry.load()

        let text = try await registry.agentsGraph().execute(
            query: Self.document, variables: ["query": "maps", "first": 1], operationName: nil, viewer: nil)

        #expect(text.contains("\"id\":\"plain\""), "\(text)")
        #expect(text.contains("Reads the maps."), "\(text)")
    }

    @Test(
        "a word of the body gives the agent, and the snippet is the sentence with the most words of the query",
        arguments: [("compass", #"["Hold the compass."]"#), ("maps", #"["Reads the maps."]"#), ("maps compass", #"["Reads the maps."]"#)])
    func theBodyIsInTheSearchAndItsSnippets(query: String, snippets: String) async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.of("plain"): AgentFolderFixture.agentText(
                name: "plain", description: "Reads the maps.", body: "Hold the compass.\nThen walk north.")
        ])
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.layer], watchService: nil)
        try await registry.load()

        let text = try await registry.agentsGraph().execute(
            query: Self.document, variables: ["query": .string(query), "first": 1], operationName: nil, viewer: nil)

        #expect(text.contains("\"id\":\"plain\""), "\(text)")
        #expect(text.contains("\"snippets\":\(snippets)"), "\(text)")
    }

    @Test("a marketplace agent refers to its marketplace")
    func aMarketplaceAgentRefersToItsMarketplace() async throws {
        let provider = try await FixtureMarketplaceProvider.make()
        defer { try? provider.delete() }
        let registry = AgentRegistry(marketplaces: provider, stack: DotfolderStack(layers: []), watchService: nil)
        try await registry.load()
        let search = AgentSearch(build: registry.currentBuild)

        for query in ["@", "marketplace:"].map({ "\($0)\"\(FixtureMarketplaceProvider.marketplaceID)\"" }) {
            let input = try AgentSearchInput(query: query, cursor: nil)
            let page = try await search.search(query: input.query, limit: Self.largeLimit, visible: { _ in true })
            #expect(Set(page.hits.map(\.id)) == Set(FixtureMarketplaceProvider.agentIDs), "\(query)")
        }
    }

    // MARK: - The pages

    @Test("the pages of the two sides give each agent one time")
    func thePagesGiveEachAgentOnce() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }
        let all = try await setup.page("layer:project").ids
        var toolIDs: [String] = []
        var endpointIDs: [String] = []
        var toolCursor: String?
        var endpointCursor: String?

        repeat {
            let answer = try await setup.search("layer:project", limit: 3, cursor: toolCursor)
            toolIDs += Self.ids(in: answer)
            toolCursor = Self.cursor(in: answer)
        } while toolCursor != nil
        repeat {
            let page = try await setup.page("layer:project", first: 3, after: endpointCursor)
            endpointIDs += page.ids
            endpointCursor = page.next
        } while endpointCursor != nil

        #expect(all.count == Self.agents.count)
        #expect(toolIDs == all)
        #expect(endpointIDs == all)
    }

    @Test("search agents and searchAgents with no size give a page of 10 agents with a cursor")
    func noSizeGivesAPageOfTen() async throws {
        let ids = (0...ListPaging.defaultSize).map(AgentFolderFixture.numberedID)
        let layer = try TemporaryLayer.make(
            holding: Dictionary(uniqueKeysWithValues: ids.map { id in
                (AgentDocumentPath.of(id), AgentFolderFixture.agentText(name: id))
            }))
        let setup = Setup(
            harness: try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer], watchService: nil)), layer: layer)
        defer { setup.delete() }

        let answer = try await setup.search("layer:project")
        let text = try await setup.harness.runHarness.registry.agentsGraph().execute(
            query: "{ searchAgents(query: \"layer:project\") { items { item { id } } nextCursor } }", variables: [:],
            operationName: nil, viewer: nil)
        let reply = try GraphQLReply(text)

        #expect(Self.ids(in: answer).count == ListPaging.defaultSize)
        #expect(Self.cursor(in: answer) != nil)
        #expect(try reply.pageItems("searchAgents").count == ListPaging.defaultSize, "\(text)")
        #expect(try reply.object("searchAgents")["nextCursor"] is String)
    }

    @Test("with no limit, a page has the agents that fit the budget, and the cursor gives the rest")
    func aPageFitsTheBudget() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }
        let full = try await setup.search("layer:project")
        // One agent line is one token.
        let countTokens: @Sendable (String) -> Int = { Self.ids(in: $0).count }
        let room = 3
        let session = ULID()
        let call = ToolContext(
            sessionID: session, runPlane: RunPlane(workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: ToolVocabulary.agentsToolName, op: Self.searchOp,
            completionToken: ToolContext.makeCompletionToken(), isCancelled: { false },
            modelTextBudget: ModelTextBudget(tokensLeft: { room }, countTokens: countTokens))

        let (first, rest) = try await ToolContext.$current.withValue(call) {
            let first = try await setup.search("layer:project")
            return (first, try await setup.search("layer:project", cursor: Self.cursor(in: first)))
        }

        #expect(Self.cursor(in: full) == nil)
        #expect(Self.cursor(in: first) != nil)
        #expect(Self.ids(in: first).count == room)
        #expect(!first.contains("[cut:"))
        #expect(Self.ids(in: first) + Self.ids(in: rest) == Self.ids(in: full))
    }

    // MARK: - The reloads

    @Test("a search that starts during a reload gives the new agent", arguments: [true, false])
    func aSearchWaitsForTheReload(usesTool: Bool) async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.of("first"): AgentFolderFixture.agentText(name: "first")
        ])
        let gate = ReloadGate()
        let registry = AgentRegistry(layers: [layer.layer], watchService: nil, conflictVersions: gate)
        let setup = Setup(harness: try await AgentsToolHarness.make(registry: registry), layer: layer)
        defer { setup.delete() }
        try layer.write(AgentFolderFixture.agentText(name: "later"), at: AgentDocumentPath.of("later"))

        gate.close()
        let reload = Task { try await registry.reload() }
        await gate.waitForArrival()
        let isDone = Mutex(false)
        async let found = {
            defer { isDone.withLock { $0 = true } }
            return usesTool ? Self.ids(in: try await setup.search("^later")) : try await setup.page("^later").ids
        }()
        while registry.currentBuild.progress.waiterCount == 0, !isDone.withLock({ $0 }) {
            await Task.yield()
        }
        #expect(!isDone.withLock { $0 }, "the search waits for the reload")
        gate.open()

        #expect(try await found == ["later"])
        try await reload.value
    }

    // MARK: - The problems

    @Test("a query, a limit and a cursor that are not valid give the problem on the two sides")
    func problems() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }
        let otherCursor = try #require(try await setup.page("layer:project", first: 1).next)

        let wrongCursor = PageError.invalidCursor.message
        for (query, cursor, code, message) in [
            ("login updated:yesterday", nil, "INVALID_QUERY", "The place in the query is 6.."),
            ("login ) screen", nil, "INVALID_QUERY", "The place in the query is 6.."),
            ("login", "no cursor", "INVALID_CURSOR", wrongCursor),
            ("login", otherCursor, "INVALID_CURSOR", wrongCursor)
        ] as [(String, String?, String, String)] {
            let answer = try await setup.search(query, cursor: cursor)
            let reply = try await setup.send(query, after: cursor)
            let response = "\(reply)"
            // The description of the response escapes a character that is not ASCII, for example the ’ of the text
            // of a person, thus the test reads each message as a string.
            let messages = (reply["errors"] as? [[String: Any]] ?? []).compactMap { $0["message"] as? String }
            #expect(ToolErrorAnswer(answer)?.code == code, "\(query): \(answer)")
            #expect(ToolErrorAnswer(answer)?.message.contains(message) == true, "\(query): \(answer)")
            #expect(response.contains(code), "\(query): \(response)")
            #expect(messages.contains { $0.contains(message) }, "\(query): \(response)")
        }
        #expect(ToolErrorAnswer(try await setup.search("login", limit: 0))?.code == "INVALID_PAGE_SIZE")
        #expect(ToolErrorAnswer(try await setup.search(" "))?.code == "INVALID_QUERY")
        #expect("\(try await setup.send(" "))".contains("INVALID_QUERY"))
        #expect("\(try await setup.send("login", first: 0))".contains("INVALID_PAGE_SIZE"))
    }

    @Test("a key that no agent has matches nothing, and the two sides name it")
    func unknownKeys() async throws {
        let setup = try await Self.makeSetup()
        defer { setup.delete() }

        let answer = try await setup.search("flavor:sweet")
        let listed = try await setup.harness.perform("list agents", ["filter": "flavor:sweet"])
        let page = try await setup.page("flavor:sweet")

        #expect(answer == AgentsToolText.noMatchingAgents(unknownKeys: ["flavor"]))
        #expect(listed == answer)
        #expect(answer.contains("flavor"))
        #expect(page.ids.isEmpty)
        #expect(page.unknownKeys == ["flavor"])
    }
}
