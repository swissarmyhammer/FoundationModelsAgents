import FoundationModels
import FoundationModelsExtras
import FoundationModelsRouter
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins the pages of `list agents` and `list schedules` of the `agents`
/// tool: pages of 10 with a cursor, the page size a parameter, and the same
/// cursor as the lists of the `agents` endpoint (`ListPaging` of
/// FoundationModelsExtras).
@Suite("Agents tool pages")
struct AgentsToolPageTests {
    /// The start of the line of the cursor of the next page.
    private static let cursorPrefix = "nextCursor: "

    /// The count of the items of a list of these tests: one more than a page.
    private static let itemCount = ListPaging.defaultSize + 1

    /// The agent of each schedule, which the fixture library has.
    private static let scheduledAgent = "code-reviewer"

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
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        return (harness, layer)
    }

    /// Makes the tool, with ``itemCount`` scheduled agents of one owner.
    ///
    /// - Parameter owner: The session that owns the schedules, or `nil` for
    ///   the host. The default is the host.
    /// - Returns: The tool harness and the ids of the schedules, oldest
    ///   first. The test deletes the harness.
    /// - Throws: The error of the harness.
    private static func schedulesSetup(owner: ULID? = nil) async throws -> (AgentsToolHarness, [String]) {
        let harness = try await AgentsToolHarness.make()
        for _ in 1...itemCount {
            _ = await harness.runner.schedule(
                AgentScheduleRequest(agent: scheduledAgent, prompt: "Review.", spec: .interval(seconds: 600), owner: owner))
        }
        return (harness, await harness.runner.scheduledTasks(owner: owner).map(\.id.description))
    }

    /// Calls an operation with a page size and a cursor.
    ///
    /// - Parameters:
    ///   - harness: The tool harness.
    ///   - op: The op.
    ///   - limit: The page size, or `nil` for none.
    ///   - cursor: The cursor, or `nil` for none.
    ///   - sessionId: The session of the list, or `nil` for none.
    /// - Returns: The answer.
    private static func call(
        _ harness: AgentsToolHarness, _ op: String, limit: Int? = nil, cursor: String? = nil, sessionId: String? = nil
    ) async throws -> String {
        var fields: [(String, any ConvertibleToGeneratedContent)] = [("op", op)]
        if let limit { fields.append(("limit", limit)) }
        if let cursor { fields.append(("cursor", cursor)) }
        if let sessionId { fields.append(("sessionId", sessionId)) }
        return try await harness.tool.call(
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
            let answer = try await call(harness, op, cursor: cursor)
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

        let cursor = try #require(Self.nextCursor(of: try await Self.call(harness, "list agents", limit: 1)))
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
            let first = try await Self.call(harness, "list agents")
            return (first, try await Self.call(harness, "list agents", limit: 1, cursor: Self.nextCursor(of: first)))
        }

        #expect(Self.ids(Self.agentIDs, in: first) == Array(Self.agentIDs.prefix(room)))
        #expect(Self.ids(Self.agentIDs, in: next) == [Self.agentIDs[room]])
    }

    // MARK: - list schedules

    @Test("list schedules gives pages of 10 scheduled agents with a cursor, each one time")
    func listSchedulesGivesPagesOfTen() async throws {
        let (harness, ids) = try await Self.schedulesSetup()
        defer { try? harness.delete() }

        let pages = try await Self.pages(of: harness, "list schedules", ids: ids)

        #expect(pages == [Array(ids.prefix(ListPaging.defaultSize)), [ids[ListPaging.defaultSize]]])
    }

    @Test("the cursor of list schedules of a session is a cursor of the schedules query of that session")
    func theListSchedulesCursorWorksInTheEndpoint() async throws {
        let session = ULID()
        let (harness, ids) = try await Self.schedulesSetup(owner: session)
        defer { try? harness.delete() }

        let answer = try await Self.call(harness, "list schedules", limit: 1, sessionId: session.description)
        let cursor = try #require(Self.nextCursor(of: answer), "\(answer)")
        let reply = try await AgentsGraphFixture.run(
            "{ schedules(first: 1, after: \"\(cursor)\", sessionId: \"\(session)\") { items { id } } }",
            on: harness.runHarness.registry.agentsGraph())

        #expect(try reply.pageItems("schedules").compactMap { $0["id"] as? String } == [ids[1]])
    }

    /// Gives the cursor of the first page of one schedule of `list schedules`
    /// with no `sessionId`, called in the session `session`.
    ///
    /// - Parameters:
    ///   - harness: The tool harness.
    ///   - session: The calling session.
    /// - Returns: The cursor.
    /// - Throws: The error of the call, or a failed requirement.
    private static func callerCursor(_ harness: AgentsToolHarness, in session: ULID) async throws -> String {
        let call = ToolContext(
            sessionID: session, runPlane: RunPlane(workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: ToolVocabulary.agentsToolName, op: ListSchedules.opString,
            completionToken: ToolContext.makeCompletionToken(), isCancelled: { false })
        let answer = try await ToolContext.$current.withValue(call) {
            try await Self.call(harness, "list schedules", limit: 1)
        }
        return try #require(Self.nextCursor(of: answer), "\(answer)")
    }

    @Test("the cursor of list schedules with no sessionId is a cursor of the schedules query of the caller's session")
    func theCallerCursorWorksInTheQueryOfTheCallerSession() async throws {
        let session = ULID()
        let (harness, ids) = try await Self.schedulesSetup(owner: session)
        defer { try? harness.delete() }

        let cursor = try await Self.callerCursor(harness, in: session)
        let reply = try await AgentsGraphFixture.run(
            "{ schedules(first: 1, after: \"\(cursor)\", sessionId: \"\(session)\") { items { id } } }",
            on: harness.runHarness.registry.agentsGraph())

        #expect(try reply.pageItems("schedules").compactMap { $0["id"] as? String } == [ids[1]])
    }

    @Test("the cursor of list schedules with no sessionId gives INVALID_CURSOR in the schedules query of each session")
    func theCallerCursorIsRefusedByTheQueryOfEachSession() async throws {
        let session = ULID()
        let (harness, _) = try await Self.schedulesSetup(owner: session)
        defer { try? harness.delete() }

        let cursor = try await Self.callerCursor(harness, in: session)
        let reply = try await AgentsGraphFixture.run(
            "{ schedules(first: 1, after: \"\(cursor)\") { items { id } } }",
            on: harness.runHarness.registry.agentsGraph())

        #expect(reply.codes == [PageError.invalidCursor.code], "\(reply.text)")
    }

    // MARK: - The page errors

    @Test(
        "a limit below one and a cursor that is not a cursor give the page error",
        arguments: ["list agents", "list schedules"],
        [(0, nil, "INVALID_PAGE_SIZE"), (nil, "not-a-cursor", "INVALID_CURSOR")] as [(Int?, String?, String)])
    func badPageArgumentsGiveThePageError(op: String, problem: (Int?, String?, String)) async throws {
        let (limit, cursor, code) = problem
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await Self.call(harness, op, limit: limit, cursor: cursor)

        #expect(answer.hasPrefix("\(code): "), "\(answer)")
    }
}
