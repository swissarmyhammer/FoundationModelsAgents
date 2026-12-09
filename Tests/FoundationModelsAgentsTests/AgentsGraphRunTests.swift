import Foundation
import FoundationModelsExtras
import FoundationModelsRouter
import GraphQL
import Testing
import ULID

@testable import FoundationModelsAgents

/// The work fields of the `agents` endpoint: `startAgent`, `sendAgent` and
/// `cancelAgent`, and the reads `agentRun(id:)` and `agentRuns`. They do the
/// work of `start agent`, `send agent`, `cancel agent` and `check agent` of
/// the `agents` tool, with the same checks.
///
/// Each test starts its runs on the runner of an ``AgentsToolHarness``, whose
/// scripted model plays one play for each run. A gated play holds the run
/// until the test opens the gate, thus no test waits on a clock.
@Suite("Agents graph runs")
struct AgentsGraphRunTests {
    // MARK: - Names

    /// The agent that each run starts.
    private static let reviewer = AgentRunTests.reviewer

    /// The prompt of each run. It is also the key of the play of the run.
    private static let prompt = "graph-run-key: review the diff"

    /// The final text of the play of a run.
    private static let finalText = "The diff is correct."

    /// The text of a message to a run.
    private static let message = "Read the tests too."

    /// An id that no agent and no run has.
    private static let unknownID = "nobody"

    /// The fields of an `AgentRun` that each document selects.
    private static let runFields = """
        { id agentId agent { id } caller parentRunId depth state startedAt result failure progress \
        workingDirectory report }
        """

    /// The document of `startAgent`.
    private static let startDocument =
        "mutation($input: StartAgentInput!) { startAgent(input: $input) \(runFields) }"

    /// The document of `sendAgent`.
    private static let sendDocument = "mutation($input: SendAgentInput!) { sendAgent(input: $input) \(runFields) }"

    /// The document of `cancelAgent`.
    private static let cancelDocument =
        "mutation($input: CancelAgentInput!) { cancelAgent(input: $input) \(runFields) }"

    /// The document of `agentRun(id:)`.
    private static let runDocument = "query($id: ID!) { agentRun(id: $id) \(runFields) }"

    /// The document of the first page of `agentRuns`.
    private static let runsDocument = "{ agentRuns { items \(runFields) nextCursor } }"

    /// The code of an input that is not valid.
    private static let invalidCode = "INVALID_AGENT"

    /// The code of an id that names nothing.
    private static let notFoundCode = "NOT_FOUND"

    /// The code of a mutation with no runner.
    private static let runnerNotAvailableCode = "RUNNER_NOT_AVAILABLE"

    /// The sentence that leads a repeated check with no progress.
    private static let unchangedSentence = AgentRun.unchangedCheckSentence

    /// A client of the host, for example the app on a Mac.
    private static let client = GraphQLViewer(clientId: "mac")

    /// The name of the tool through which a model sends a GraphQL document.
    private static let graphQLToolName = "graphql"

    /// The op of the call of that tool.
    private static let graphQLOperation = "query"

    // MARK: - Support

    /// Makes a harness whose one play waits for `gate`, then finishes. A
    /// message to the run gets an answer of its own.
    ///
    /// - Parameter gate: The gate of the play.
    /// - Returns: The harness. The test deletes it.
    /// - Throws: The error of the harness.
    private static func harness(gate: ScriptedGate) async throws -> AgentsToolHarness {
        try await AgentsToolHarness.make(
            script: ScriptedAgentScript([
                ScriptedAgentPlay(key: prompt, steps: [.wait(gate), .finalText(finalText), .finalTextOfLastPrompt])
            ]))
    }

    /// Runs one document on the endpoint of the registry of a harness.
    ///
    /// - Parameters:
    ///   - document: The document.
    ///   - variables: The variables. The default has none.
    ///   - harness: The harness.
    ///   - viewer: The client, or `nil` for the agent.
    /// - Returns: The response.
    /// - Throws: The fault of the endpoint.
    private static func run(
        _ document: String, variables: [String: Map] = [:], on harness: AgentsToolHarness,
        viewer: GraphQLViewer? = nil
    ) async throws -> GraphQLReply {
        try await AgentsGraphFixture.run(
            document, variables: variables, on: try harness.runHarness.registry.agentsGraph(), viewer: viewer)
    }

    /// Starts a run of the reviewer through `startAgent`.
    ///
    /// - Parameters:
    ///   - harness: The harness.
    ///   - fields: The fields that replace or add to the valid input.
    ///   - viewer: The client, or `nil` for the agent.
    /// - Returns: The response.
    /// - Throws: The fault of the endpoint.
    private static func start(
        on harness: AgentsToolHarness, _ fields: [String: Map] = [:], viewer: GraphQLViewer? = nil
    ) async throws -> GraphQLReply {
        let valid: [String: Map] = ["name": .string(reviewer), "prompt": .string(prompt)]
        return try await run(
            startDocument, variables: AgentsGraphMutationTests.input(valid.merging(fields) { $1 }), on: harness,
            viewer: viewer)
    }

    /// Starts a gated run through `startAgent`, and waits until its turn is
    /// in the gate.
    ///
    /// - Parameters:
    ///   - gate: The gate of the play.
    ///   - harness: The harness.
    /// - Returns: The run.
    /// - Throws: A failed requirement when the run did not start or ended
    ///   before the gate.
    private static func startGatedRun(gate: ScriptedGate, on harness: AgentsToolHarness) async throws -> AgentRun {
        let reply = try await start(on: harness)
        let run = try await Self.run(in: reply, field: "startAgent", of: harness)
        #expect(await gate.waitForArrival(orEndOf: run), "\(reply.text)")
        return run
    }

    /// Finds the run of the `AgentRun` object of a response.
    ///
    /// - Parameters:
    ///   - reply: The response.
    ///   - field: The response key of the object.
    ///   - harness: The harness whose runner holds the run.
    /// - Returns: The run.
    /// - Throws: A failed requirement when the response has no run.
    private static func run(in reply: GraphQLReply, field: String, of harness: AgentsToolHarness) async throws -> AgentRun {
        let id = try #require(try reply.object(field)["id"] as? String, "\(reply.text)")
        let runID = try #require(ULID(ulidString: id))
        return try #require(await harness.runner.run(id: runID))
    }

    /// Gives the `id` input of a send or a cancel.
    ///
    /// - Parameters:
    ///   - id: The id of the run.
    ///   - fields: The other fields.
    /// - Returns: The variables.
    private static func input(id: String, _ fields: [String: Map] = [:]) -> [String: Map] {
        AgentsGraphMutationTests.input(fields.merging(["id": .string(id)]) { $1 })
    }

    /// Gives the correction of the tool for a start of ``unknownID``.
    ///
    /// - Parameter context: The context of the caller, for the agents that
    ///   it can start.
    /// - Returns: The correction of ``AgentsToolText/unknownAgent(_:available:)``.
    private static func unknownAgentCorrection(startableIn context: AgentsToolContext) -> String {
        AgentsToolText.unknownAgent(unknownID, available: context.startableAgents().map(\.id)).correction
    }

    /// Makes the context of a tool call of a model in the session `session`.
    ///
    /// - Parameter session: The session of the model.
    /// - Returns: The context.
    private static func modelCall(in session: ULID) -> ToolContext {
        ToolContext(
            sessionID: session, runPlane: RunPlane(workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: graphQLToolName, op: graphQLOperation,
            completionToken: ToolContext.makeCompletionToken(), isCancelled: { false })
    }

    // MARK: - startAgent and agentRun

    @Test("startAgent gives the run at once, and agentRun gives FINISHED with the result after its end")
    func startThenCheckUntilFinished() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        let running = try await Self.run(Self.runDocument, variables: ["id": .string(run.id.description)], on: harness)
        gate.open()
        _ = try await run.result()
        let finished = try await Self.run(
            Self.runDocument, variables: ["id": .string(run.id.description)], on: harness)

        #expect(try running.object("agentRun")["state"] as? String == "RUNNING")
        let object = try finished.object("agentRun")
        #expect(object["state"] as? String == "FINISHED")
        #expect(object["result"] as? String == Self.finalText)
        #expect(object["agentId"] as? String == Self.reviewer)
        #expect(object["caller"] is NSNull)
        #expect(object["report"] as? String == run.report)
    }

    @Test("a run whose setup failed is a FAILED run, not an error")
    func setupFailureGivesAFailedRun() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        try Data([0xFF, 0xFE]).write(
            to: harness.runHarness.workingDirectory.appendingPathComponent(AgentRunHarness.agentsMdName))

        let reply = try await Self.start(on: harness)

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("startAgent")["state"] as? String == "FAILED")
        #expect(try reply.object("startAgent")["failure"] is String)
    }

    @Test("startAgent of an agent that no catalog has gives NOT_FOUND")
    func unknownAgentIsNotFound() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let reply = try await Self.start(on: harness, ["name": .string(Self.unknownID)])

        #expect(reply.codes == [Self.notFoundCode])
    }

    @Test("startAgent of an agent that no catalog has gives the correction of the tool")
    func unknownAgentHasTheCorrectionOfTheTool() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let reply = try await Self.start(on: harness, ["name": .string(Self.unknownID)])

        let expected = Self.unknownAgentCorrection(startableIn: AgentsToolContext(runner: harness.runner))
        #expect(reply.corrections == [expected], "\(reply.text)")
    }

    @Test("startAgent of a model with an agent that no catalog has gives the correction of the tool")
    func modelUnknownAgentHasTheCorrectionOfTheTool() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let session = ULID()

        let (reply, expected) = try await ToolContext.$current.withValue(Self.modelCall(in: session)) {
            (
                try await Self.start(on: harness, ["name": .string(Self.unknownID)]),
                Self.unknownAgentCorrection(startableIn: await harness.runner.endpointContext(ofSession: session))
            )
        }

        #expect(reply.corrections == [expected], "\(reply.text)")
    }

    @Test("startAgent with a blank prompt gives INVALID_AGENT")
    func blankPromptIsInvalid() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let reply = try await Self.start(on: harness, ["prompt": .string("  ")])

        #expect(reply.codes == [Self.invalidCode])
    }

    @Test("startAgent with a folder that does not exist gives INVALID_AGENT")
    func missingFolderIsInvalid() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let reply = try await Self.start(on: harness, ["workingDirectory": .string("no-such-folder")])

        #expect(reply.codes == [Self.invalidCode])
    }

    // MARK: - An unknown run

    @Test("sendAgent and cancelAgent of a run that no runner has give NOT_FOUND", arguments: [sendDocument, cancelDocument])
    func unknownRunIsNotFound(document: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let fields: [String: Map] = document == Self.sendDocument ? ["message": .string(Self.message)] : [:]

        let reply = try await Self.run(document, variables: Self.input(id: ULID().description, fields), on: harness)

        #expect(reply.codes == [Self.notFoundCode])
    }

    @Test(
        "sendAgent and cancelAgent of a run that no runner has give the correction of the tool",
        arguments: [sendDocument, cancelDocument])
    func unknownRunHasTheCorrectionOfTheTool(document: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let fields: [String: Map] = document == Self.sendDocument ? ["message": .string(Self.message)] : [:]
        let id = ULID().description

        let reply = try await Self.run(document, variables: Self.input(id: id, fields), on: harness)

        #expect(reply.corrections == [AgentsToolText.unknownRun(id, ids: []).correction], "\(reply.text)")
    }

    @Test("agentRun of a run that no runner has gives null")
    func unknownRunReadsNull() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let reply = try await Self.run(Self.runDocument, variables: ["id": .string(ULID().description)], on: harness)

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(reply.isNull("agentRun"))
    }

    // MARK: - sendAgent and cancelAgent

    @Test("sendAgent gives the message to a run in operation")
    func sendGivesTheMessage() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        let reply = try await Self.run(
            Self.sendDocument, variables: Self.input(id: run.id.description, ["message": .string(Self.message)]),
            on: harness)
        gate.open()
        _ = try await run.result()

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("sendAgent")["id"] as? String == run.id.description)
    }

    @Test("sendAgent with a blank message gives INVALID_AGENT")
    func blankMessageIsInvalid() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        let reply = try await Self.run(
            Self.sendDocument, variables: Self.input(id: run.id.description, ["message": .string(" ")]), on: harness)
        gate.open()
        _ = try await run.result()

        #expect(reply.codes == [Self.invalidCode])
    }

    @Test("sendAgent to a run that ended gives INVALID_AGENT")
    func sendToAnEndedRunIsInvalid() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        gate.open()
        _ = try await run.result()
        let reply = try await Self.run(
            Self.sendDocument, variables: Self.input(id: run.id.description, ["message": .string(Self.message)]),
            on: harness)

        #expect(reply.codes == [Self.invalidCode])
    }

    @Test("cancelAgent cancels a run in operation")
    func cancelCancelsTheRun() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        let reply = try await Self.run(Self.cancelDocument, variables: Self.input(id: run.id.description), on: harness)
        let final = await run.finalState()

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(final == .cancelled)
    }

    // MARK: - The viewer

    @Test("a client of the host sees each run, also a run of a model session")
    func clientSeesEachRun() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }
        let session = ULID()

        let started = try await ToolContext.$current.withValue(Self.modelCall(in: session)) {
            try await Self.start(on: harness)
        }
        let run = try await Self.run(in: started, field: "startAgent", of: harness)
        #expect(await gate.waitForArrival(orEndOf: run))
        let page = try await Self.run(Self.runsDocument, on: harness, viewer: Self.client)
        gate.open()
        _ = try await run.result()

        #expect(try started.object("startAgent")["caller"] as? String == session.description)
        #expect(try page.pageItems("agentRuns").map { $0["id"] as? String } == [run.id.description])
    }

    @Test("a model sees only the runs of its own session")
    func modelSeesOnlyItsRuns() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        let (one, page) = try await ToolContext.$current.withValue(Self.modelCall(in: ULID())) {
            (
                try await Self.run(Self.runDocument, variables: ["id": .string(run.id.description)], on: harness),
                try await Self.run(Self.runsDocument, on: harness)
            )
        }
        gate.open()
        _ = try await run.result()

        #expect(one.isNull("agentRun"), "\(one.text)")
        #expect(try page.pageItems("agentRuns").isEmpty)
    }

    @Test("agentRuns gives pages of the size of first, with a cursor")
    func runsArePaged() async throws {
        let harness = try await AgentsToolHarness.make(
            script: ScriptedAgentScript([ScriptedAgentPlay(key: Self.prompt, steps: [.finalTextOfLastPrompt])]))
        defer { try? harness.delete() }
        for _ in 0..<2 {
            let run = try await Self.run(in: try await Self.start(on: harness), field: "startAgent", of: harness)
            _ = await run.finalState()
        }

        let first = try await Self.run("{ agentRuns(first: 1) { items { id } nextCursor } }", on: harness)
        let cursor = try #require(try first.object("agentRuns")["nextCursor"] as? String)
        let second = try await Self.run(
            "query($after: String) { agentRuns(first: 1, after: $after) { items { id } nextCursor } }",
            variables: ["after": .string(cursor)], on: harness)

        let ids = try (first.pageItems("agentRuns") + second.pageItems("agentRuns")).compactMap { $0["id"] as? String }
        #expect(ids == (await harness.runner.runs(caller: nil)).map(\.id.description))
        #expect(second.isNull("agentRuns") == false)
        #expect(try second.object("agentRuns")["nextCursor"] is NSNull)
    }

    // MARK: - The check memory of the tool

    @Test("agentRun does not change the next check agent of the tool")
    func readDoesNotTouchTheCheckMemory() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        _ = try await Self.run(Self.runDocument, variables: ["id": .string(run.id.description)], on: harness)
        _ = try await Self.run(Self.runsDocument, on: harness)
        let checked = try await harness.call("check agent", ["id": run.id.description])
        gate.open()
        _ = try await run.result()

        #expect(!checked.hasPrefix(Self.unchangedSentence), "\(checked)")
    }

    // MARK: - The runner

    @Test("each work mutation gives RUNNER_NOT_AVAILABLE after the runner stops", arguments: [startDocument, sendDocument, cancelDocument])
    func stoppedRunnerIsNotAvailable(document: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        await harness.runner.stop()
        let variables = document == Self.startDocument
            ? AgentsGraphMutationTests.input(["name": .string(Self.reviewer), "prompt": .string(Self.prompt)])
            : Self.input(id: ULID().description, document == Self.sendDocument ? ["message": .string(Self.message)] : [:])

        let reply = try await Self.run(document, variables: variables, on: harness)

        #expect(reply.codes == [Self.runnerNotAvailableCode])
    }

    // MARK: - Aliases

    @Test("runAgent names startAgent, and an agent id alias names the name of the input")
    func runAgentAndSubagentTypeStart() async throws {
        let harness = try await AgentsToolHarness.make(
            script: ScriptedAgentScript([ScriptedAgentPlay(key: Self.prompt, steps: [.finalText(Self.finalText)])]))
        defer { try? harness.delete() }

        let reply = try await Self.run(
            "mutation { runAgent(input: {subagentType: \"\(Self.reviewer)\", prompt: \"\(Self.prompt)\"}) { id agentId } }",
            on: harness)
        let run = try await Self.run(in: reply, field: "runAgent", of: harness)
        _ = await run.finalState()

        #expect(try reply.object("runAgent")["agentId"] as? String == Self.reviewer)
        #expect(reply.rewrites.map { $0.to }.contains("startAgent"))
    }

    @Test("stopAgent names cancelAgent, and agentId names the id of the run")
    func stopAgentCancels() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        let reply = try await Self.run(
            "mutation { stopAgent(input: {agentId: \"\(run.id)\"}) { id } }", on: harness)
        let final = await run.finalState()

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(final == .cancelled)
    }

    @Test("subagentType names an agent, never the id of a run")
    func subagentTypeIsNoRunID() async throws {
        let gate = ScriptedGate()
        let harness = try await Self.harness(gate: gate)
        defer { try? harness.delete() }

        let run = try await Self.startGatedRun(gate: gate, on: harness)
        let reply = try await Self.run("{ agentRun(subagentType: \"\(run.id)\") { id } }", on: harness)
        gate.open()
        _ = try await run.result()

        #expect(!reply.codes.isEmpty, "\(reply.text)")
        #expect(reply.data?["agentRun"] as? [String: Any] == nil)
    }

    // MARK: - The names of the tool

    @Test("each input field of a work mutation is a parameter of its tool operation, and the reverse")
    func inputFieldsAreTheParametersOfTheTool() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let schema = try buildSchema(source: try harness.runHarness.registry.agentsGraph().schema)
        let descriptors = harness.tool.operationTool.operationDescriptors
        let pairs = [
            ("start agent", "StartAgentInput"), ("send agent", "SendAgentInput"), ("cancel agent", "CancelAgentInput")
        ]

        for (op, inputType) in pairs {
            let parameters = try #require(descriptors.first { $0.opString == op }).parameters.map(\.name)
            let input = try #require(schema.getType(name: inputType) as? GraphQLInputObjectType)
            #expect(Set(try input.fields().keys) == Set(parameters), "\(op)")
        }
        let checkParameters = try #require(descriptors.first { $0.opString == "check agent" }).parameters.map(\.name)
        let runArguments = try #require(try schema.queryType?.fields()["agentRun"]).args.map(\.key)
        #expect(Set(runArguments) == Set(checkParameters))
    }
}
