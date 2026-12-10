import FoundationModelsExtras
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins that the tasks that follow the reloads for an `agents` tool do not
/// keep the graph of a closed session: the context of the tool, and its
/// runner.
///
/// A test keeps only weak references to that graph, thus a task that holds it
/// shows as a reference that is not `nil`. The context is a struct, thus the
/// record of its started runs, which only the context holds, stands for it.
@Suite("The follow tasks of the agents tool")
struct AgentsToolStopFollowingTests {
    /// The agent that the catalog of each test starts with.
    private static let firstAgent = "first-agent"

    /// The agent that a reload adds, thus the tool posts a notice.
    private static let addedAgent = "added-agent"

    /// A session sink that holds each catalog notice at a gate, also when the
    /// task that posts it is cancelled. Thus a test keeps the task that
    /// follows the reloads in operation.
    private actor HoldingSink: OperationEventSink, CatalogNoticeSink {
        /// The gate that holds the post of a notice.
        nonisolated let gate = ScriptedGate()

        /// `true` after the post of a notice passed the gate.
        private(set) var hasTakenNotice = false

        /// Drops `event`: these tests read only the notices.
        func post(event: OperationEvent) {}

        /// Holds the post of `notice` until the gate opens.
        func post(catalogNotice notice: CatalogChangeNotice) async {
            await gate.waitThroughCancel()
            hasTakenNotice = true
        }
    }

    /// An `agents` tool whose context and runner only the tool holds.
    private struct Subject {
        /// The layer of the registry.
        let layer: TemporaryLayer

        /// The harness of the profile and of the registry of the runner.
        let harness: AgentRunHarness

        /// The tool. A test sets it to `nil` to release it.
        var tool: AgentsTool?

        /// The runner of the tool.
        weak var runner: AgentRunner?

        /// The record of the started runs of the context of the tool.
        weak var startedRuns: StartedRuns?

        /// Makes the tool over a layer with one agent.
        ///
        /// - Returns: The subject. The test calls ``delete()``.
        /// - Throws: The error of the file system, of the harness, or of
        ///   `AgentsTool.make`.
        static func make() async throws -> Subject {
            let layer = try TemporaryLayer.makeEmpty()
            try Self.write(AgentsToolStopFollowingTests.firstAgent, in: layer)
            let harness = try await AgentRunHarness.make(
                script: ScriptedAgentScript([]), registry: AgentRegistry(layers: [layer.layer], watchService: nil))
            let tool = try await AgentsTool.make(context: AgentsToolContext(runner: harness.makeRunner()))
            return Subject(
                layer: layer, harness: harness, tool: tool, runner: tool.context.runner,
                startedRuns: tool.context.startedRuns)
        }

        /// Joins a new session with a holding sink to the notice board of the
        /// tool, adds an agent, and waits until the task that follows the
        /// reloads is in the post of the notice.
        ///
        /// - Returns: The sink, which holds the task until its gate opens.
        /// - Throws: The error of the file system or of the reload, or a
        ///   `#require` failure when the session did not join the board.
        func holdFollowTaskInPost() async throws -> HoldingSink {
            let board = try #require(tool?.catalogNoticeBoard)
            let sessionID = ULID()
            let sink = HoldingSink()
            board.join(
                MountSite(
                    sessionID: sessionID,
                    runPlane: RunPlane(userPresence: .interactive, workRegistry: WorkRegistry(sessionID: sessionID)),
                    sink: sink, inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace,
                    correctiveRetryCap: nil, personNoticeSink: DroppingPersonNoticeSink(), workingDirectory: nil))
            try #require(board.sessionIDs == [sessionID])
            try Self.write(AgentsToolStopFollowingTests.addedAgent, in: layer)
            try await harness.registry.reload()
            await sink.gate.waitForArrival()
            return sink
        }

        /// Removes the folders of the subject.
        func delete() {
            try? harness.delete()
            try? layer.delete()
        }

        /// Writes the file of the agent `name` into `layer`.
        ///
        /// - Parameters:
        ///   - name: The id of the agent.
        ///   - layer: The layer.
        /// - Throws: The error of the file system.
        private static func write(_ name: String, in layer: TemporaryLayer) throws {
            try layer.write(AgentFolderFixture.agentText(name: name), at: AgentDocumentPath.of(name))
        }
    }

    @Test("when stopFollowing returns, the follow task ended, and a release of the tool frees the context and the runner")
    func stopFollowingEndsTheTaskThenTheReleaseFreesTheGraph() async throws {
        var subject = try await Subject.make()
        defer { subject.delete() }
        let sink = try await subject.holdFollowTaskInPost()
        // The held post ends only after the cancel of its task. A stop that does not cancel the
        // task, or that does not wait for it, returns while the post is held, and the test fails.
        let opener = Task {
            await sink.gate.waitForCancel()
            sink.gate.open()
        }

        await subject.tool?.stopFollowing()
        let didEndPost = await sink.hasTakenNotice
        subject.tool = nil

        #expect(didEndPost)
        #expect(subject.runner == nil)
        #expect(subject.startedRuns == nil)
        sink.gate.open()
        withExtendedLifetime(opener) {}
    }

    @Test("a release of the tool with no stop frees the context and the runner while the follow task works")
    func releaseWithNoStopFreesTheGraph() async throws {
        var subject = try await Subject.make()
        defer { subject.delete() }
        let sink = try await subject.holdFollowTaskInPost()

        subject.tool = nil

        #expect(subject.runner == nil)
        #expect(subject.startedRuns == nil)
        sink.gate.open()
    }

    @Test("stopFollowing cancels the task of the agent search that follows the reloads")
    func stopFollowingCancelsTheSearchTask() async throws {
        let subject = try await Subject.make()
        defer { subject.delete() }
        let search = try #require(await subject.runner?.agentSearch)

        await subject.tool?.stopFollowing()

        #expect(search.following?.isCancelled == true)
    }

    @Test("a release of the tool with no stop frees the index of the agent search")
    func releaseWithNoStopFreesTheSearchIndex() async throws {
        var subject = try await Subject.make()
        defer { subject.delete() }
        weak let index = await subject.runner?.agentSearch.index

        subject.tool = nil

        #expect(index == nil)
    }
}
