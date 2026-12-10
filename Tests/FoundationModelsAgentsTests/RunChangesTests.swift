import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import GraphQL
import Testing
import ULID

/// Pins `runChanges(after:)` and `runCursor` of the `agents` endpoint: one
/// change for each start of a run, each change of its status, and its end, in
/// the shared form of the changes, with the visibility of `agentRuns`.
///
/// Each test reads the cursor before its work, waits until the feed of the
/// runs appended each change of the work (``RunChangeFeed/flushed()``), and
/// reads the changes from the first cursor through the newest one. With no
/// change the two cursors are the same and the list is empty: a missing
/// change fails a test, and does not hold it.
@Suite("The changes of the runs")
struct RunChangesTests {
    private static let agent = "run-changes-worker"
    private static let firstPrompt = "run-changes-key"
    private static let field = "runChanges"
    private static let cursorField = "runCursor"

    /// The agent file: one agent with no tool.
    private static let agentFiles = [
        AgentDocumentPath.of(agent): """
            ---
            name: \(agent)
            description: Works for the tests of the run changes.
            ---

            You work.
            """
    ]

    /// The play of each run: one final answer.
    private static let play = ScriptedAgentPlay(key: firstPrompt, steps: [.finalText("done")])

    /// Runs `work`, and gives the changes that the endpoint gives after the
    /// cursor of before the work, through the newest one.
    ///
    /// - Parameters:
    ///   - harness: The harness of the registry.
    ///   - work: The work.
    /// - Returns: The changes, the cursor before the work, and the newest
    ///   cursor.
    /// - Throws: The error of the work, or of the endpoint.
    private static func changes(
        in harness: AgentRunHarness, during work: () async throws -> Void
    ) async throws -> (events: [ChangeEvent], start: String, end: String) {
        let endpoint = try harness.registry.agentsGraph()
        let start = try await ChangeEvent.cursor(of: endpoint, field: cursorField)
        try await work()
        await harness.registry.runners.runChanges.flushed()
        let end = try await ChangeEvent.cursor(of: endpoint, field: cursorField)
        let events = try await ChangeEvent.events(after: start, through: end, of: endpoint, field: field)
        return (events, start, end)
    }

    /// The changes of one run that answers at once: its start, the change of
    /// its status to waiting for its children at the end of its answer, and
    /// its end.
    ///
    /// - Parameter id: The id of the run.
    /// - Returns: The changes.
    private static func lifeOfARun(_ id: String) -> [ChangedIDs] {
        [ChangedIDs(added: [id]), ChangedIDs(changed: [id]), ChangedIDs(changed: [id])]
    }

    @Test("the start of a run gives its id in added, and a change of its status and its end give it in changed")
    func startAndEndGiveChanges() async throws {
        try await AgentRunHarness.withLayer(holding: Self.agentFiles, plays: [Self.play]) { harness in
            var id = ""
            let read = try await Self.changes(in: harness) {
                let run = try await harness.makeRunner().start(Self.agent, prompt: Self.firstPrompt)
                _ = try await run.result()
                id = run.id.description
            }

            // The answer of the run ends before the run ends: its status changes to waiting for its children.
            #expect(read.events.map(\.ids) == Self.lifeOfARun(id))
        }
    }

    @Test("a cursor of a change resumes after it, runCursor is the newest change, and a bad cursor gives RESYNC_REQUIRED")
    func cursorResumesAfterTheChange() async throws {
        try await AgentRunHarness.withLayer(holding: Self.agentFiles, plays: [Self.play]) { harness in
            let endpoint = try harness.registry.agentsGraph()
            let read = try await Self.changes(in: harness) {
                _ = try await harness.makeRunner().start(Self.agent, prompt: Self.firstPrompt).result()
            }
            let first = try #require(read.events.first)

            let resumed = try await ChangeEvent.events(after: first.cursor, through: read.end, of: endpoint, field: Self.field)
            var refused = try await endpoint.subscribe(
                query: "subscription { \(Self.field)(after: \"not-a-cursor\") { cursor } }", variables: [:],
                operationName: nil, viewer: nil
            ).makeAsyncIterator()
            let codes = try GraphQLReply(try #require(try await refused.next())).codes

            #expect(resumed.map(\.cursor) == read.events.dropFirst().map(\.cursor))
            #expect(read.events.last?.cursor == read.end)
            #expect(codes == ["RESYNC_REQUIRED"])
        }
    }

    @Test("a model sees the changes of the runs of its session only; a person sees each run")
    func modelSeesItsOwnRunsOnly() async throws {
        try await AgentRunHarness.withLayer(holding: Self.agentFiles, plays: [Self.play]) { harness in
            let endpoint = try harness.registry.agentsGraph()
            let runner = harness.makeRunner()
            let session = ULID()
            let model = ToolContext.testModelCall(in: session)
            var hostID = ""
            var modelID = ""

            // The run of the model comes last, thus the newest change is visible to the model too.
            let read = try await Self.changes(in: harness) {
                let hostRun = try await runner.start(Self.agent, prompt: Self.firstPrompt)
                _ = try await hostRun.result()
                hostID = hostRun.id.description
                let started = try await ToolContext.$current.withValue(model) {
                    try GraphQLReply(
                        await endpoint.execute(
                            query: "mutation($input: StartAgentInput!) { startAgent(input: $input) { id } }",
                            variables: AgentsGraphMutationTests.input([
                                "name": .string(Self.agent), "prompt": .string(Self.firstPrompt)
                            ]), operationName: nil, viewer: nil))
                }
                modelID = try #require(try started.object("startAgent")["id"] as? String, "\(started.text)")
                let modelRun = try #require(await runner.runs(caller: session).first)
                _ = try await modelRun.result()
            }
            let modelEvents = try await ToolContext.$current.withValue(model) {
                try await ChangeEvent.events(after: read.start, through: read.end, of: endpoint, field: Self.field)
            }

            #expect(read.events.map(\.ids) == Self.lifeOfARun(hostID) + Self.lifeOfARun(modelID))
            #expect(modelEvents.map(\.ids) == Self.lifeOfARun(modelID))
        }
    }
}
