import FoundationModels
import FoundationModelsExtras
import FoundationModelsRouter
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins the pages of `list agents` of the `agents` tool: pages of 10 with a
/// cursor, the page size a parameter, and the same cursor as the list of the
/// `agents` endpoint (`ListPaging` of FoundationModelsExtras).
@Suite("Agents tool pages")
struct AgentsToolPageTests {
    /// The start of the line of the cursor of the next page.
    private static let cursorPrefix = "nextCursor: "

    /// The count of the items of a list of these tests: one more than a page.
    private static let itemCount = ListPaging.defaultSize + 1

    /// The ids of the agents of ``agentsSetup()``, in the order of the list.
    private static let agentIDs = (1...itemCount).map(AgentFolderFixture.numberedID)

    /// Makes the tool over a layer with ``itemCount`` agents.
    ///
    /// - Returns: The tool harness and its layer. The test deletes both.
    /// - Throws: The error of the file system, or of the harness.
    private static func agentsSetup() async throws -> (AgentsToolHarness, TemporaryLayer) {
        let layer = try TemporaryLayer.make(
            holding: Dictionary(uniqueKeysWithValues: agentIDs.map { id in
                (AgentFolderFixture.documentPath(of: id), AgentFolderFixture.agentText(name: id))
            }))
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer], watchService: nil))
        return (harness, layer)
    }

    /// Runs an operation with a page size and a cursor through
    /// `OperationTool.perform(_:)`: `list agents` is in GraphQL only.
    ///
    /// - Parameters:
    ///   - harness: The tool harness.
    ///   - op: The op.
    ///   - limit: The page size, or `nil` for none.
    ///   - cursor: The cursor, or `nil` for none.
    /// - Returns: The answer.
    private static func perform(
        _ harness: AgentsToolHarness, _ op: String, limit: Int? = nil, cursor: String? = nil
    ) async throws -> String {
        var fields: [(String, any ConvertibleToGeneratedContent)] = [("op", op)]
        if let limit { fields.append(("limit", limit)) }
        if let cursor { fields.append(("cursor", cursor)) }
        return try await harness.perform(
            arguments: GeneratedContent(properties: fields, uniquingKeysWith: { _, last in last }))
    }

    /// Gives the cursor of the next page of an answer.
    ///
    /// - Parameter answer: The answer.
    /// - Returns: The cursor, or `nil` when the answer has none.
    private static func nextCursor(of answer: String) -> String? {
        answer.split(separator: "\n").first { $0.hasPrefix(cursorPrefix) }.map { line in
            String(line.dropFirst(cursorPrefix.count))
        }
    }

    /// Gives each id of a list that is in an answer, in the order of the list.
    ///
    /// - Parameters:
    ///   - ids: The ids of the list.
    ///   - answer: The answer.
    /// - Returns: The ids that the answer holds.
    private static func ids(_ ids: [String], in answer: String) -> [String] {
        ids.filter(answer.contains)
    }

    /// Reads each page of an operation, with no limit.
    ///
    /// - Parameters:
    ///   - harness: The tool harness.
    ///   - op: The op.
    ///   - ids: The ids of the list.
    /// - Returns: The ids of each page, in order.
    private static func pages(
        of harness: AgentsToolHarness, _ op: String, ids: [String]
    ) async throws -> [[String]] {
        var pages: [[String]] = []
        var cursor: String?
        repeat {
            let answer = try await perform(harness, op, cursor: cursor)
            pages.append(Self.ids(ids, in: answer))
            cursor = nextCursor(of: answer)
        } while cursor != nil
        return pages
    }

    // MARK: - list agents

    @Test("list agents gives pages of 10 agents with a cursor, each agent one time")
    func listAgentsGivesPagesOfTen() async throws {
        let (harness, layer) = try await Self.agentsSetup()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        let pages = try await Self.pages(of: harness, "list agents", ids: Self.agentIDs)

        #expect(pages == [Array(Self.agentIDs.prefix(ListPaging.defaultSize)), [Self.agentIDs[ListPaging.defaultSize]]])
    }

    @Test("the cursor of list agents is a cursor of the agents query of the endpoint")
    func theListAgentsCursorWorksInTheEndpoint() async throws {
        let (harness, layer) = try await Self.agentsSetup()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        let cursor = try #require(Self.nextCursor(of: try await Self.perform(harness, "list agents", limit: 1)))
        let reply = try await AgentsGraphFixture.run(
            "{ agents(first: 1, after: \"\(cursor)\") { items { id } } }",
            on: harness.runHarness.registry.agentsGraph())

        #expect(try reply.pageItems("agents").compactMap { $0["id"] as? String } == [Self.agentIDs[1]])
    }

    @Test("a page of list agents that does not fit the room of the call gives fewer agents, and its cursor gives the next one")
    func aListAgentsPageFitsTheRoom() async throws {
        let (harness, layer) = try await Self.agentsSetup()
        defer {
            try? harness.delete()
            try? layer.delete()
        }
        // One agent line is one token.
        let room = 3
        let countTokens: @Sendable (String) -> Int = { text in text.split(separator: "\n").filter { $0.hasPrefix("- ") }.count }
        let session = ULID()
        let call = ToolContext(
            sessionID: session, runPlane: RunPlane(workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: ToolVocabulary.agentsToolName, op: ListAgents.opString,
            completionToken: ToolContext.makeCompletionToken(), isCancelled: { false },
            modelTextBudget: ModelTextBudget(tokensLeft: { room }, countTokens: countTokens))

        let (first, next) = try await ToolContext.$current.withValue(call) {
            let first = try await Self.perform(harness, "list agents")
            return (first, try await Self.perform(harness, "list agents", limit: 1, cursor: Self.nextCursor(of: first)))
        }

        #expect(Self.ids(Self.agentIDs, in: first) == Array(Self.agentIDs.prefix(room)))
        #expect(Self.ids(Self.agentIDs, in: next) == [Self.agentIDs[room]])
    }

    // MARK: - The page errors

    @Test(
        "a limit below one and a cursor that is not a cursor give the page error",
        arguments: ["list agents"],
        [(0, nil, "INVALID_PAGE_SIZE"), (nil, "not-a-cursor", "INVALID_CURSOR")] as [(Int?, String?, String)])
    func badPageArgumentsGiveThePageError(op: String, problem: (Int?, String?, String)) async throws {
        let (limit, cursor, code) = problem
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await Self.perform(harness, op, limit: limit, cursor: cursor)

        #expect(ToolErrorAnswer(answer)?.code == code, "\(answer)")
    }
}
