@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Testing

/// Pins the host-driven part of `AgentRunner`: start, the run index, the
/// records of finished runs, `catalog()`, and `stop()`.
///
/// Each test resolves its own scripted profile, which records to its own
/// temporary folder. A play matches by a key in the prompt of the run.
@Suite("Agent runner")
struct AgentRunnerTests {
    /// The agent of the fixture library that each run starts.
    private static let reviewer = AgentRunTests.reviewer

    /// The agent of the fixture library that runs on the `standard` slot.
    /// The slots have separate models, thus a turn on each slot can wait in
    /// its gate at one time.
    private static let testWriter = AgentRunTests.testWriter

    /// The prompt of the first run. It is also the key of its play.
    private static let firstPrompt = "first-run-key: review the parser"

    /// The prompt of the second run. It is also the key of its play.
    private static let secondPrompt = "second-run-key: review the writer"

    /// The final text of the first play.
    private static let firstText = "The parser is correct."

    /// The final text of the second play.
    private static let secondText = "The writer is correct."

    /// A name that no agent of the fixture library has.
    private static let unknownName = "no-such-agent"

    /// The count of later records in the record test.
    private static let laterRecordCount = 101

    /// The id of the broken fixture whose `model` matches no slot.
    private static let unknownModelAgent = "unknown-model"

    /// The `model` value of ``unknownModelAgent``.
    private static let unknownModelValue = "no-such-model"

    /// The id of the broken fixture whose `disallowedTools` names no tool.
    private static let unknownToolAgent = "unknown-disallowed-tool"

    /// The tool name of ``unknownToolAgent`` that matches no tool.
    private static let unknownToolName = "NoSuchTool"

    /// The agent of the fixture library whose `tools` key has an `Agent`
    /// entry.
    private static let lead = NestedRunTests.lead

    /// The key of the play of the parent session of the tool-start test.
    private static let parentKey = "runner-parent-play-key"

    /// The prompt of the parent session of the tool-start test.
    private static let parentPrompt = "Start the reviewer through the runner."

    /// The final text of the parent session of the tool-start test.
    private static let parentText = "The parent started a reviewer."

    /// The arguments of the scripted call of the probe tool.
    private static let probeArguments = #"{"text":"start"}"#

    /// A script with one play for each of the two prompts.
    ///
    /// - Parameters:
    ///   - first: The steps of the play of ``firstPrompt``.
    ///   - second: The steps of the play of ``secondPrompt``.
    /// - Returns: The script.
    private static func script(first: [ScriptedAgentStep], second: [ScriptedAgentStep]) -> ScriptedAgentScript {
        ScriptedAgentScript([
            ScriptedAgentPlay(key: firstPrompt, steps: first),
            ScriptedAgentPlay(key: secondPrompt, steps: second)
        ])
    }

    /// A registry over the broken agent fixtures, as one project layer.
    ///
    /// - Returns: The registry. It is not loaded.
    private static func brokenRegistry() -> AgentRegistry {
        AgentRegistry(layers: [
            DotfolderStack.Layer(
                source: .project, root: FixtureLibrary.brokenAgentsDirectory.deletingLastPathComponent())
        ], watchService: nil)
    }

    /// Gives the warnings of `catalog` about the agent `agent`.
    ///
    /// - Parameters:
    ///   - catalog: The catalog.
    ///   - agent: The id of the agent.
    /// - Returns: The message of each warning of the agent.
    private static func warnings(in catalog: AgentCatalog, about agent: String) -> [String] {
        catalog.diagnostics.filter { $0.severity == .warning && $0.agent == agent }.map(\.message)
    }

    @Test("two host-driven runs with async let finish independently with their own texts")
    func asyncLetRunsFinishIndependently() async throws {
        let harness = try await AgentRunHarness.make(
            script: Self.script(first: [.finalText(Self.firstText)], second: [.finalText(Self.secondText)]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()

        async let first = runner.start(Self.reviewer, prompt: Self.firstPrompt).result()
        async let second = runner.start(Self.reviewer, prompt: Self.secondPrompt).result()
        let texts = try await [first, second]

        #expect(texts == [Self.firstText, Self.secondText])
        #expect(harness.script.prompts.sorted() == [Self.firstPrompt, Self.secondPrompt])
        #expect(await runner.runs.isEmpty)
    }

    @Test("start with an unknown name throws unknownAgent with the available names")
    func unknownNameThrowsWithAvailableNames() async throws {
        let harness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()

        await #expect(
            throws: AgentRunnerError.unknownAgent(
                name: Self.unknownName, available: FixtureLibrary.localAgentIDs.sorted())
        ) {
            try await runner.start(Self.unknownName, prompt: Self.firstPrompt)
        }
        #expect(await runner.runs.isEmpty)
    }

    @Test("before registry.load(), start throws catalogNotLoaded and starts no run")
    func unloadedRegistryThrowsCatalogNotLoaded() async throws {
        let harness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? harness.delete() }
        let runner = AgentRunner(
            registry: AgentRegistry(stack: FixtureLibrary.stack(), watchService: nil), environment: harness.environment)

        await #expect(throws: AgentRunnerError.catalogNotLoaded) {
            try await runner.start(Self.reviewer, prompt: Self.firstPrompt)
        }
        #expect(await runner.runs.isEmpty)
    }

    @Test("after registry.load(), start of the same runner works")
    func startWorksAfterTheFirstLoad() async throws {
        let harness = try await AgentRunHarness.make(
            script: Self.script(first: [.finalText(Self.firstText)], second: []))
        defer { try? harness.delete() }
        let registry = AgentRegistry(stack: FixtureLibrary.stack(), watchService: nil)
        let runner = AgentRunner(registry: registry, environment: harness.environment)
        await #expect(throws: AgentRunnerError.catalogNotLoaded) {
            try await runner.start(Self.reviewer, prompt: Self.firstPrompt)
        }

        try await registry.load()
        let text = try await runner.start(Self.reviewer, prompt: Self.firstPrompt).result()

        #expect(text == Self.firstText)
    }

    @Test("run(id:) finds a running run, then the record of the finished run")
    func runByIDFindsRunningRunAndRecord() async throws {
        let gate = ScriptedGate()
        let harness = try await AgentRunHarness.make(
            script: Self.script(first: [.wait(gate), .finalText(Self.firstText)], second: []))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()

        let run = try await runner.start(Self.reviewer, prompt: Self.firstPrompt)
        try #require(await gate.waitForArrival(orEndOf: run))
        let running = try #require(await runner.run(id: run.id))
        #expect(running === run)
        #expect(running.state == .running)
        #expect(await runner.runs.map(\.id) == [run.id])
        gate.open()
        _ = try await run.result()
        let record = try #require(await runner.run(id: run.id))

        #expect(record === run)
        #expect(record.state == .finished(Self.firstText))
        #expect(record.agent.id == Self.reviewer)
        #expect(record.caller == nil)
        #expect(record.depth == AgentRunner.hostDepth)
        #expect(record.slot == .flash)
        #expect(record.heldSession == nil)
        #expect(await runner.runs.isEmpty)
    }

    @Test("a run is in the index when its session reaches a step, also before start returns")
    func runIsInIndexWhenItsSessionRuns() async throws {
        let gate = ScriptedGate()
        let harness = try await AgentRunHarness.make(
            script: Self.script(first: [.wait(gate), .finalText(Self.firstText)], second: []))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()

        async let started = runner.start(Self.reviewer, prompt: Self.firstPrompt)
        await gate.waitForArrival()
        let indexed = await runner.runs(caller: nil)
        gate.open()
        let run = try await started

        #expect(indexed.map(\.id) == [run.id])
        #expect(try await run.result() == Self.firstText)
    }

    @Test("the runner keeps the record of the oldest finished run after more than 100 later runs")
    func theOldestFinishedRunKeepsItsRecord() async throws {
        let harness = try await AgentRunHarness.make(
            script: Self.script(first: [.finalText(Self.firstText)], second: [.finalText(Self.secondText)]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()
        let oldest = try await runner.start(Self.reviewer, prompt: Self.firstPrompt)
        _ = try await oldest.result()
        let later = try await runner.start(Self.reviewer, prompt: Self.secondPrompt)
        _ = try await later.result()

        await runner.addRecords(of: later, count: Self.laterRecordCount)

        #expect(await runner.run(id: oldest.id) === oldest)
        #expect(await runner.runs(caller: nil).first === oldest)
        #expect(oldest.state == .finished(Self.firstText))
    }

    @Test("catalog() has a warning for unknown-model.md and for an unknown tool name")
    func catalogHasModelAndToolWarnings() async throws {
        let harness = try await AgentRunHarness.make(
            script: ScriptedAgentScript([]), registry: Self.brokenRegistry())
        defer { try? harness.delete() }
        let runner = harness.makeRunner()

        let catalog = runner.catalog()
        let registryCatalog = harness.registry.catalog()
        let modelWarnings = Self.warnings(in: catalog, about: Self.unknownModelAgent)
        let toolWarnings = Self.warnings(in: catalog, about: Self.unknownToolAgent)

        #expect(modelWarnings.count == 1)
        #expect(modelWarnings.allSatisfy { $0.contains(Self.unknownModelValue) })
        #expect(toolWarnings.count == 1)
        #expect(toolWarnings.allSatisfy { $0.contains(Self.unknownToolName) })
        #expect(Self.warnings(in: registryCatalog, about: Self.unknownModelAgent).isEmpty)
        #expect(Self.warnings(in: registryCatalog, about: Self.unknownToolAgent).isEmpty)
        #expect(catalog.definitions.map(\.id) == registryCatalog.definitions.map(\.id))
        #expect(Array(catalog.diagnostics.prefix(registryCatalog.diagnostics.count)) == registryCatalog.diagnostics)
    }

    @Test("with maxDepth at the host depth, catalog() warns that a host-started run of an Agent entry gets no agents tool")
    func catalogAtHostDepthWarnsAboutTheHostStartedRun() async throws {
        let harness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner(maxDepth: AgentRunner.hostDepth)

        let leadWarnings = Self.warnings(in: runner.catalog(), about: Self.lead)
        let warning = try #require(leadWarnings.first)

        #expect(leadWarnings.count == 1)
        #expect(warning.contains(ToolResolverTests.hostStartedMaxDepthPhrase))
        #expect(warning.contains(ToolResolverTests.callerRunMaxDepthPhrase))
    }

    @Test("stop() cancels two gated runs, and both reach .cancelled")
    func stopCancelsGatedRuns() async throws {
        let firstGate = ScriptedGate()
        let secondGate = ScriptedGate()
        let harness = try await AgentRunHarness.make(
            script: Self.script(
                first: [.wait(firstGate), .finalText(Self.firstText)],
                second: [.wait(secondGate), .finalText(Self.secondText)]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()
        let first = try await runner.start(Self.reviewer, prompt: Self.firstPrompt)
        let second = try await runner.start(Self.testWriter, prompt: Self.secondPrompt)
        try #require(await firstGate.waitForArrival(orEndOf: first))
        try #require(await secondGate.waitForArrival(orEndOf: second))

        await runner.stop()

        #expect(first.state == .cancelled)
        #expect(second.state == .cancelled)
        #expect(first.heldSession == nil)
        #expect(second.heldSession == nil)
        #expect(await runner.runs.isEmpty)
        #expect(await runner.run(id: first.id) === first)
    }

    @Test("the index finds a run that a tool call started by its id and by its caller")
    func toolStartedRunIsInIndex() async throws {
        let harness = try await AgentRunHarness.make(
            script: ScriptedAgentScript([
                ScriptedAgentPlay(
                    key: Self.parentKey,
                    steps: [
                        .toolCall(name: AgentStartProbe.toolName, argumentsJSON: Self.probeArguments),
                        .finalText(Self.parentText)
                    ]),
                ScriptedAgentPlay(key: Self.firstPrompt, steps: [.finalText(Self.firstText)])
            ]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()
        let definition = try #require(harness.registry.catalog().definition(named: Self.reviewer))
        let probe = AgentStartProbe { context in
            await runner.start(
                AgentRunRequest(
                    definition: definition, prompt: Self.firstPrompt, context: context,
                    inheritedSlot: .standard, depth: AgentRunner.hostDepth, parent: nil, agentsTool: nil))
        }
        let parent = AgentRunHarness.makeRootSession(
            on: harness.profile.standard, instructions: Self.parentKey, tools: [probe])

        #expect(try await parent.respond(to: Self.parentPrompt) == Self.parentText)
        let started = try #require(probe.started)
        #expect(await runner.run(id: started.run.id) === started.run)
        #expect(await runner.runs(caller: parent.id).map(\.id) == [started.run.id])
        #expect(try await started.run.result() == Self.firstText)
        #expect(await runner.run(id: started.run.id) === started.run)
        #expect(await runner.runs(caller: parent.id).map(\.id) == [started.run.id])
        #expect(started.run.caller == parent.id)
        await parent.close()
    }
}

extension AgentRunner {
    /// Adds more records of a finished run, thus a test needs no run for each
    /// record.
    ///
    /// - Parameters:
    ///   - run: The finished run.
    ///   - count: The count of records to add.
    fileprivate func addRecords(of run: AgentRun, count: Int) {
        retireEndedRuns()
        records += Array(repeating: run, count: count)
    }
}
