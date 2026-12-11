@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Testing

/// Pins the operations of the `agents` tool: the success texts, the
/// corrective texts, the verb aliases, and the plain-text answer.
///
/// The tests call the tool outside a Router session, as a host does, thus
/// `ToolContext.current` is `nil` and no run posts a final message. A play
/// matches by a key in the prompt of the run.
@Suite("Agents tool operations")
struct AgentsToolOperationsTests {
    /// A failure that a scripted step throws.
    private enum ScriptedFailure: Error {
        /// The model call of the step failed.
        case broken
    }

    /// The agent of the fixture library that each run starts. It runs on
    /// the `flash` slot.
    private static let reviewer = AgentRunTests.reviewer

    /// An agent of the fixture library that is not the agent of the gated run.
    private static let otherAgent = "test-writer"

    /// The prompt of each run. It is also the key of the play of the run.
    private static let prompt = "operations-run-key: review the diff"

    /// The prompt of a child run. It is also the key of its play.
    private static let childPrompt = "operations-child-key: review the parser"

    /// The final text of the play of a run.
    private static let finalText = "The diff is correct."

    /// The model-visible agents of the fixture library, in catalog order.
    private static let visibleAgents = ["code-reviewer", "internal-helper", "lead", "test-writer"]

    /// A name that no agent of the fixture library has.
    private static let unknownName = "no-such-agent"

    /// An id that no run has.
    private static let unknownID = "no-such-run"

    /// A filter with a phrase that only the description of the project copy of
    /// code-reviewer holds, in a different case.
    private static let qualityFilter = "\"QUALITY and best\""

    /// The line of the project copy of code-reviewer.
    private static let reviewerLine =
        "- code-reviewer: Reviews code for quality and best practices. This is the project copy."

    /// The start of each agent line: a dash and a space.
    private static let linePrefix = "- "

    /// The count of paragraphs of a `list agents` answer: the lines, then
    /// the delegation sentence.
    private static let listParagraphCount = 2

    /// A filter with a phrase that no agent holds.
    private static let unmatchedFilter = "\"no agent holds this text\""

    /// The text between the agent lines and the delegation sentence.
    private static let paragraphBreak = "\n\n"

    /// A script with one play for ``prompt``.
    ///
    /// - Parameter steps: The steps of the play.
    /// - Returns: The script.
    private static func script(_ steps: [ScriptedAgentStep]) -> ScriptedAgentScript {
        ScriptedAgentScript([ScriptedAgentPlay(key: prompt, steps: steps)])
    }

    /// The fields of a `start agent` payload.
    ///
    /// - Parameters:
    ///   - name: The name of the agent.
    ///   - prompt: The prompt of the run.
    /// - Returns: The fields.
    private static func startFields(_ name: String, prompt: String = prompt) -> [String: String] {
        ["name": name, "prompt": prompt]
    }

    /// The fields of a payload that names the run `run`.
    ///
    /// - Parameter run: The run.
    /// - Returns: The fields.
    private static func idFields(_ run: AgentRun) -> [String: String] {
        ["id": run.id.description]
    }

    /// Gives the answer of a call that names the run `run`, a run of
    /// ``reviewer``, and the agent ``otherAgent``. The run is the one run of
    /// the caller.
    ///
    /// - Parameter run: The run.
    /// - Returns: The `toolAnswer` of the refusal of
    ///   ``AgentsToolText/otherAgentOfRun(_:of:named:ids:)``.
    private static func otherAgentAnswer(of run: AgentRun) -> String {
        AgentsToolRefusal.invalid(
            AgentsToolText.otherAgentOfRun(
                run.id.description, of: reviewer, named: otherAgent, ids: [run.id.description])
        ).toolAnswer
    }

    /// Gives the text of a model failure.
    ///
    /// - Parameter state: The state of a run.
    /// - Returns: The text of ``AgentRunFailure/modelFailed(_:)``, or `nil`
    ///   for each other state.
    private static func modelFailureText(_ state: AgentRunState) -> String? {
        if case .failed(.modelFailed(let text)) = state {
            return text
        }
        return nil
    }

    /// Gives the `check agent` text of a run whose first generation call is
    /// in its gate: the heading, the shared pending-work instruction, and the
    /// progress line with no pass, no tool call, and no text.
    ///
    /// - Parameter run: The gated run.
    /// - Returns: The text.
    static func gatedReport(of run: AgentRun) -> String {
        """
        Agent code-reviewer (\(run.id)) is still working.
        \(PendingRunEnvelope.pendingWorkInstruction)
        Progress: 0 passes; last tools: none; text so far: none.
        """
    }

    /// Starts one gated run of the reviewer through the tool.
    ///
    /// - Parameters:
    ///   - harness: The harness of the tool.
    ///   - gate: The gate of the play of the run.
    ///   - operation: The op of the start payload.
    /// - Returns: The answer of the start, and the run when its turn is in
    ///   the gate.
    private static func startGatedRun(
        in harness: AgentsToolHarness, gate: ScriptedGate, operation: String = "start agent"
    ) async throws -> (answer: String, run: AgentRun) {
        let answer = try await harness.call(operation, startFields(reviewer))
        let run = try #require(await harness.runner.runs.first)
        await gate.waitForArrival()
        return (answer, run)
    }

    @Test("list agents gives a line for each model-visible agent, then the delegation sentence")
    func listGivesLinesThenDelegationSentence() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.perform("list agents")
        let parts = answer.components(separatedBy: Self.paragraphBreak)
        let lineNames = parts.first?.split(separator: "\n").map { line in
            String(line.dropFirst(Self.linePrefix.count).prefix { $0 != ":" })
        }

        #expect(parts.count == Self.listParagraphCount)
        #expect(parts.first?.split(separator: "\n").allSatisfy { $0.hasPrefix(Self.linePrefix) } == true)
        #expect(lineNames == Self.visibleAgents)
        #expect(parts.last == AgentsToolDescription.delegationSentence)
    }

    @Test("list agents with a filter keeps the matches, and the case does not matter")
    func listFilterIgnoresCase() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.perform("list agents", ["filter": Self.qualityFilter])

        #expect(answer == Self.reviewerLine + Self.paragraphBreak + AgentsToolDescription.delegationSentence)
    }

    @Test("list agents with no match, and over an empty catalog, is a success that tells it")
    func listWithNoMatchTellsIt() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let (emptyHarness, layer) = try await AgentsToolHarness.makeEmpty()
        defer {
            try? emptyHarness.delete()
            try? layer.delete()
        }

        #expect(try await harness.perform("list agents", ["filter": Self.unmatchedFilter]) == AgentsToolText.noMatchingAgents)
        #expect(try await emptyHarness.perform("list agents") == "No agents are available.")
    }

    @Test("the answer is plain text, not the JSON string that OperationTool makes")
    func answerIsPlainText() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.perform("list agents")

        #expect(!answer.hasPrefix("\""))
        #expect(answer.contains("\n"))
        #expect(!answer.contains("\\n"))
    }

    @Test("start agent answers with the run id at once, and check agent on the gated run returns at once")
    func startThenCheckGatedRun() async throws {
        let gate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(script: Self.script([.wait(gate), .finalText(Self.finalText)]))
        defer { try? harness.delete() }

        let (answer, run) = try await Self.startGatedRun(in: harness, gate: gate)
        let running = try await harness.call("check agent", Self.idFields(run))
        gate.open()
        _ = try await run.result()
        let finished = try await harness.call("check agent", Self.idFields(run))

        #expect(
            answer == """
                Agent code-reviewer started with the id \(run.id). \
                Ask about it with {"op": "check agent", "id": "\(run.id)"}.
                """)
        #expect(running == Self.gatedReport(of: run))
        #expect(finished == "Agent code-reviewer (\(run.id)) finished.\n\n\(Self.finalText)")
        #expect(run.context == nil)
    }

    @Test("check agent on a failed run gives the reason")
    func checkFailedRunGivesReason() async throws {
        let harness = try await AgentsToolHarness.make(script: Self.script([.fail(ScriptedFailure.broken)]))
        defer { try? harness.delete() }

        _ = try await harness.call("start agent", Self.startFields(Self.reviewer))
        let run = try #require(await harness.runner.runs(caller: nil).first)
        let state = await run.finalState()
        let failureText = try #require(Self.modelFailureText(state))
        let answer = try await harness.call("check agent", Self.idFields(run))

        #expect(answer == "Agent code-reviewer (\(run.id)) failed: the model failed: \(failureText).")
    }

    @Test(
        "cancel agent with the id of a run and the name of another agent changes nothing, and names the two",
        arguments: ["name", "agentName", "agentType", "subagent", "subagentType", "agent_name"])
    func cancelWithAnotherAgentNameChangesNothing(key: String) async throws {
        let gate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(script: Self.script([.wait(gate), .finalText(Self.finalText)]))
        defer { try? harness.delete() }
        let (_, run) = try await Self.startGatedRun(in: harness, gate: gate)

        let answer = try await harness.call("cancel agent", ["id": run.id.description, key: Self.otherAgent])

        #expect(answer == Self.otherAgentAnswer(of: run))
        #expect(run.state == .running)
        gate.open()
    }

    @Test("check agent and send agent with the id of a run and the name of another agent are refused")
    func checkAndSendWithAnotherAgentNameAreRefused() async throws {
        let gate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(script: Self.script([.wait(gate), .finalText(Self.finalText)]))
        defer { try? harness.delete() }
        let (_, run) = try await Self.startGatedRun(in: harness, gate: gate)
        let fields = ["id": run.id.description, "agentName": Self.otherAgent]
        let corrective = Self.otherAgentAnswer(of: run)

        let checked = try await harness.call("check agent", fields)
        let sent = try await harness.call("send agent", fields.merging(["message": Self.prompt]) { given, _ in given })

        #expect([checked, sent] == [corrective, corrective])
        gate.open()
    }

    @Test("an agent name that is the agent of the run is accepted, in any case")
    func theAgentOfTheRunIsAccepted() async throws {
        let gate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(script: Self.script([.wait(gate), .finalText(Self.finalText)]))
        defer { try? harness.delete() }
        let (_, run) = try await Self.startGatedRun(in: harness, gate: gate)

        let answer = try await harness.call("check agent", ["id": run.id.description, "agentName": Self.reviewer.uppercased()])

        #expect(answer == IgnoredKeys.text(Self.gatedReport(of: run), ignoring: ["agentName"], has: ["id"]))
        gate.open()
    }

    @Test("cancel agent sends the cancel, check agent then tells cancelled, and a second cancel finds it ended")
    func cancelThenCheckCancelledRun() async throws {
        let gate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(script: Self.script([.wait(gate), .finalText(Self.finalText)]))
        defer { try? harness.delete() }

        let (_, run) = try await Self.startGatedRun(in: harness, gate: gate)
        let cancelled = try await harness.call("cancel agent", Self.idFields(run))
        // A cancelled run stays cancelled when its gate opens. A run that did
        // not get the cancel finishes, thus the wait ends also then.
        gate.open()
        #expect(await run.finalState() == .cancelled)
        let checked = try await harness.call("check agent", Self.idFields(run))
        let second = try await harness.call("cancel agent", Self.idFields(run))

        #expect(
            cancelled == """
                The cancel of Agent code-reviewer (\(run.id)) was sent (cancelled). \
                The run stops when its current step ends.
                """)
        #expect(checked == "Agent code-reviewer (\(run.id)) was cancelled.")
        #expect(
            second == """
                The run ended before the cancel.

                Agent code-reviewer (\(run.id)) was cancelled.
                """)
    }

    @Test("cancel agent on a finished run names the agent one time, then gives the full final text")
    func cancelFinishedRunNamesAgentOneTime() async throws {
        let harness = try await AgentsToolHarness.make(script: Self.script([.finalText(Self.finalText)]))
        defer { try? harness.delete() }

        _ = try await harness.call("start agent", Self.startFields(Self.reviewer))
        let run = try #require(await harness.runner.runs(caller: nil).first)
        _ = try await run.result()
        let answer = try await harness.call("cancel agent", Self.idFields(run))

        #expect(
            answer == """
                The run ended before the cancel.

                Agent code-reviewer (\(run.id)) finished.

                \(Self.finalText)
                """)
        #expect(answer.ranges(of: "Agent \(Self.reviewer)").count == 1)
    }

    @Test("each verb alias reaches its operation: all, run, status, stop")
    func verbAliasesReachOperations() async throws {
        let gate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(script: Self.script([.wait(gate), .finalText(Self.finalText)]))
        defer { try? harness.delete() }

        let listed = try await harness.perform("all agents")
        let (started, run) = try await Self.startGatedRun(in: harness, gate: gate, operation: "run agent")
        let status = try await harness.call("status agent", Self.idFields(run))
        let stopped = try await harness.call("stop agent", Self.idFields(run))
        // A cancelled run stays cancelled when its gate opens. A run that did
        // not get the cancel finishes, thus the wait ends also then.
        gate.open()

        #expect(listed == (try await harness.perform("list agents")))
        #expect(started.hasPrefix("Agent code-reviewer started with the id \(run.id)."))
        #expect(status == Self.gatedReport(of: run))
        #expect(stopped.hasPrefix("The cancel of Agent code-reviewer (\(run.id)) was sent"))
        #expect(await run.finalState() == .cancelled)
    }

    @Test("start agent with an unknown name gives a corrective with the available names")
    func startUnknownNameIsCorrective() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call("start agent", Self.startFields(Self.unknownName))

        #expect(
            ToolErrorAnswer(answer)?.correction == """
                No agent has the name no-such-agent. \
                The agents that you can start are: code-reviewer, internal-helper, lead, test-writer.
                """)
        #expect(await harness.runner.runs.isEmpty)
    }

    @Test("start agent with a name outside Agent(a, b) gives a corrective with the permitted names")
    func startNameOutsideAllowedIsCorrective() async throws {
        let harness = try await AgentsToolHarness.make(allowedNames: [AgentRunTests.testWriter])
        defer { try? harness.delete() }

        let answer = try await harness.call("start agent", Self.startFields(Self.reviewer))

        #expect(
            ToolErrorAnswer(answer)?.correction
                == "You cannot start the agent code-reviewer. The agents that you can start are: test-writer.")
        #expect(await harness.runner.runs.isEmpty)
    }

    @Test("start agent with a blank prompt gives a corrective")
    func startBlankPromptIsCorrective() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call("start agent", Self.startFields(Self.reviewer, prompt: " \n "))

        #expect(answer == AgentWorkRefusal.invalid(AgentsToolText.blankPrompt).toolAnswer)
        #expect(await harness.runner.runs.isEmpty)
    }

    @Test("check agent and cancel agent with an unknown id give a corrective with the ids of the caller")
    func unknownIDIsCorrective() async throws {
        let harness = try await AgentsToolHarness.make(script: Self.script([.finalText(Self.finalText)]))
        defer { try? harness.delete() }

        let before = try await harness.call("check agent", ["id": Self.unknownID])
        _ = try await harness.call("start agent", Self.startFields(Self.reviewer))
        let run = try #require(await harness.runner.runs(caller: nil).first)
        _ = try await run.result()
        let checked = try await harness.call("check agent", ["id": Self.unknownID])
        let cancelled = try await harness.call("cancel agent", ["id": Self.unknownID])

        #expect(before == AgentWorkRefusal.notFound(AgentsToolText.unknownRun(Self.unknownID, ids: [])).toolAnswer)
        #expect(
            checked
                == AgentWorkRefusal.notFound(
                    AgentsToolText.unknownRun(Self.unknownID, ids: [run.id.description])
                ).toolAnswer)
        #expect(cancelled == checked)
    }

    @Test("check agent with no id and no run is the success You have no runs.")
    func checkWithNoIDAndNoRunGivesNoRuns() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call("check agent")

        #expect(answer == "You have no runs.")
    }
}

extension AgentsToolOperationsTests {
    /// A script for a lead run that starts a child, waits on `leadGate`,
    /// then fails. The child holds on `childGate` also when it is
    /// cancelled. The held turn does not hold the end of the child, thus a
    /// test also holds the `sessionEnding` closure of the host to keep the
    /// lead in the cancel of its child.
    ///
    /// - Parameters:
    ///   - leadGate: The gate of the lead after it started the child.
    ///   - childGate: The gate of the child that a cancel does not open.
    /// - Returns: The script.
    private static func childCancelScript(leadGate: ScriptedGate, childGate: ScriptedGate) -> ScriptedAgentScript {
        let startChild = NestedRunTests.startStep(reviewer, prompt: childPrompt)
        return ScriptedAgentScript([
            ScriptedAgentPlay(key: prompt, steps: [startChild, .wait(leadGate), .fail(ScriptedFailure.broken)]),
            ScriptedAgentPlay(key: childPrompt, steps: [.holdThroughCancel(childGate), .finalText(finalText)])
        ])
    }

    @Test("cancel agent after the final state is known, while the run cancels its child, tells that the run ended")
    func cancelDuringChildCancelFindsRunEnded() async throws {
        let leadGate = ScriptedGate()
        let childGate = ScriptedGate()
        let endMark = ScriptedGate()
        // The first mark is the mark of the child: the lead waits for its child before its own end.
        let harness = try await AgentsToolHarness.make(
            script: Self.childCancelScript(leadGate: leadGate, childGate: childGate),
            sessionEnding: { _, _ in await endMark.waitThroughCancel() })
        defer { try? harness.delete() }

        _ = try await harness.call("start agent", Self.startFields(NestedRunTests.lead))
        let run = try #require(await harness.runner.runs(caller: nil).first)
        try #require(await leadGate.waitForArrival(orEndOf: run))
        try harness.runHarness.script.requirePendingStarts()
        await childGate.waitForArrival()
        leadGate.open()
        await childGate.waitForCancel()
        try #require(await endMark.waitForArrival(orEndOf: run))
        let stateInCleanup = run.state
        let answer = try await harness.call("cancel agent", Self.idFields(run))
        childGate.open()
        endMark.open()
        let failureText = try #require(Self.modelFailureText(await run.finalState()))

        #expect(stateInCleanup == .running)
        #expect(
            answer == """
                The run ended before the cancel.

                Agent lead (\(run.id)) failed: the model failed: \(failureText).
                """)
    }
}
