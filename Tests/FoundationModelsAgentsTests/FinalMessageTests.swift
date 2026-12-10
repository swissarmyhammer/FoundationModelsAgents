@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Testing

/// Pins the final message of a run: a scripted root session calls
/// `start agent`. With the settle period 0 of the harness, the call answers
/// at once with the pending envelope of the Router. With the default settle
/// period, a run that ends fast gives its final message in band. The
/// background body of the call waits for the run, and gives the final
/// message text of the run as the detail of the Router run. The Router
/// records the terminal, emits `runSettled`, and gives the final message to
/// the root session as mail. The pump of the Router starts the answer to that
/// mail with no call of the test.
@Suite("Final message")
struct FinalMessageTests {
    /// A failure that a scripted step throws.
    private enum ScriptedFailure: Error {
        /// The model call of the step failed.
        case broken
    }

    /// The key of the play of the root session. It is the instructions of
    /// the root session.
    private static let rootKey = "final-root-play-key"

    /// The first prompt of the root session.
    private static let rootPrompt = "Give the review to an agent."

    /// The answer of the first answer of the root session.
    private static let rootText = "I started a reviewer."

    /// The prompt of the child run. It is also the key of its play.
    private static let childPrompt = "final-child-key: review the parser"

    /// The final text of the child run.
    private static let childText = "The parser is correct."

    /// The count of copies of ``childText`` in the long final text.
    private static let longTextCopies = 300

    /// The length that the long final text is above: the tail limit that
    /// an older Router put on the detail of a terminal.
    private static let oldDetailLimit = 4096

    /// The default settle period of a call, as a period of a run clock.
    private static let defaultSettlePeriod = Duration.seconds(AgentEnvironment.defaultInlineSettleGrace)

    /// The mark of a pending envelope of the Router in a tool output.
    private static let pendingMark = #""pending":true"#

    /// The arguments of the scripted `start agent` call of the root session.
    private static let startArguments = """
        {"op": "start agent", "name": "code-reviewer", "prompt": "\(childPrompt)"}
        """

    /// Makes a script: the root session starts the child, waits on
    /// `rootGate` when one is given, answers, then answers the mail of the
    /// child with that mail. The child plays `childSteps`.
    ///
    /// - Parameters:
    ///   - childSteps: The steps of the play of the child run.
    ///   - rootGate: A gate that holds the first answer of the root session
    ///     after the tool call, or `nil`.
    /// - Returns: The script.
    private static func script(
        child childSteps: [ScriptedAgentStep], rootGate: ScriptedGate? = nil
    ) -> ScriptedAgentScript {
        let gateSteps = rootGate.map { [ScriptedAgentStep.wait($0)] } ?? []
        let rootSteps =
            [ScriptedAgentStep.agentsToolCall(startArguments)]
            + gateSteps + [.finalText(rootText), .finalTextOfLastPrompt]
        return ScriptedAgentScript([
            ScriptedAgentPlay(key: rootKey, steps: rootSteps),
            ScriptedAgentPlay(key: childPrompt, steps: childSteps)
        ])
    }

    /// Gives the one run that the root session started.
    ///
    /// The Router answers each `start agent` call before its body adds the
    /// run, and the child can arrive at its gate before the runner has the
    /// run. Thus the call first waits until the body of each open
    /// `start agent` call added its run, and then reads the runs.
    ///
    /// - Parameters:
    ///   - harness: The harness of the tool.
    ///   - root: The root session.
    /// - Returns: The run.
    /// - Throws: The error of `#require` when the root session started no run.
    private static func childRun(in harness: AgentsToolHarness, of root: any RoutedSession) async throws -> AgentRun {
        await harness.tool.context.startedRuns.waitForStarts()
        let runs = await harness.runner.runs(caller: root.id)
        #expect(runs.count == 1)
        return try #require(runs.first)
    }

    /// Makes a root session with the `agents` tool of `harness` and
    /// `AgentEnvironment.defaultInlineSettleGrace` as its settle period.
    ///
    /// - Parameter harness: The harness of the tool.
    /// - Returns: The session.
    private static func makeRootSessionWithDefaultSettlePeriod(in harness: AgentsToolHarness) -> any RoutedSession {
        AgentRunHarness.makeRootSession(
            on: harness.runHarness.profile.standard, instructions: rootKey, tools: [harness.tool],
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace)
    }

    /// Gives the detail of the final message of a code-reviewer run that
    /// finished with `text`.
    ///
    /// - Parameters:
    ///   - run: The run.
    ///   - text: The reply of the last answer of the run.
    /// - Returns: "Agent code-reviewer (`id`) finished.", a blank line, and
    ///   `text`.
    private static func finishedDetail(of run: AgentRun, text: String) -> String {
        "Agent code-reviewer (\(run.id)) finished.\n\n\(text)"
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

    @Test("start agent answers with the pending envelope, and the Router records the final message at the end")
    func startReturnsPendingEnvelopeAndRouterRecordsFinalMessage() async throws {
        let childGate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(
            script: Self.script(child: [.wait(childGate), .finalText(Self.childText)]))
        defer { try? harness.delete() }
        let root = harness.makeRootSession(instructions: Self.rootKey)
        let events = await root.streamSessionEvents()

        let answer = try await root.respond(to: Self.rootPrompt)
        let run = try await Self.childRun(in: harness, of: root)
        await childGate.waitForArrival()
        let postsWhileRunning = try NestedRunTests.posts(of: run, in: root.recordingDirectory)
        childGate.open()
        _ = try await run.result()
        let settled = try await NestedRunTests.settlement(of: run, in: events)
        let postsAfterFinish = try NestedRunTests.posts(of: run, in: root.recordingDirectory)
        await root.close()

        #expect(answer == Self.rootText)
        #expect(run.caller == root.id)
        #expect(harness.runHarness.script.toolOutputs.first?.contains(Self.pendingMark) == true)
        #expect(postsWhileRunning.isEmpty)
        #expect(settled.detail == Self.finishedDetail(of: run, text: Self.childText))
        #expect(postsAfterFinish.map(\.detail) == [Self.finishedDetail(of: run, text: Self.childText)])
        #expect(postsAfterFinish.map(\.outcome) == [.succeeded])
        #expect(postsAfterFinish.map(\.tool) == [ToolVocabulary.agentsToolName])
    }

    @Test(
        "with a settle period of 0, a child that ends at once gives its final message as mail, not in the start answer")
    func fastChildOfRootSessionComesAsMail() async throws {
        let harness = try await AgentsToolHarness.make(script: Self.script(child: [.finalText(Self.childText)]))
        defer { try? harness.delete() }
        // The harness gives the root session a settle period of 0, thus the fast child goes to the background.
        let root = harness.makeRootSession(instructions: Self.rootKey)
        let events = await root.streamSessionEvents()

        #expect(try await root.respond(to: Self.rootPrompt) == Self.rootText)
        let startAnswer = try #require(harness.runHarness.script.toolOutputs.first)
        try #require(startAnswer.contains(Self.pendingMark), "The start answer was: \(startAnswer)")
        let terminal = try await NestedRunTests.firstSettlement(in: events)
        let run = try await Self.childRun(in: harness, of: root)
        try await NestedRunTests.arrival(ofPromptContaining: Self.childText, in: harness.runHarness.script)
        let mailPrompt = try #require(harness.runHarness.script.prompts.last)
        await root.close()

        #expect(terminal.correlationID == run.context?.completionToken)
        #expect(!startAnswer.contains(Self.childText))
        #expect(mailPrompt.contains(Self.finishedDetail(of: run, text: Self.childText)))
    }

    @Test(
        "with the default settle period, a child that ends fast gives its final message in the start answer, and no mail")
    func fastChildInTheSettlePeriodAnswersInBand() async throws {
        let clock = ManualRunClock()
        let rootGate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(
            script: Self.script(child: [.finalText(Self.childText)], rootGate: rootGate), runClock: clock)
        defer { try? harness.delete() }
        let root = Self.makeRootSessionWithDefaultSettlePeriod(in: harness)
        let events = await root.streamSessionEvents()

        let answering = Task { try await root.respond(to: Self.rootPrompt) }
        let settled = try await NestedRunTests.firstSettlement(in: events)
        // runSettled comes when the child posts its terminal, before the call claims the result. The root arrives
        // at its gate only after the call answered. Thus the advance comes after the start answer, and the settle
        // period cannot end first.
        try #require(await rootGate.waitForArrival(orEndOf: answering))
        let startAnswer = try #require(harness.runHarness.script.toolOutputs.first)
        clock.advance(by: Self.defaultSettlePeriod)
        rootGate.open()
        let answer = try await answering.value
        let run = try await Self.childRun(in: harness, of: root)
        await root.close()
        var laterSettledEvents = 0
        var mailAnswers = 0
        var mailAnswerFilter = MailAnswerFilter()
        // close() ends the event stream, thus this loop reads each event after the first runSettled.
        for await output in events {
            if case .runSettled = output.event {
                laterSettledEvents += 1
            }
            if mailAnswerFilter.answerToMailAlone(in: output.event) != nil {
                mailAnswers += 1
            }
        }

        #expect(answer == Self.rootText)
        #expect(!startAnswer.contains(Self.pendingMark))
        #expect(startAnswer.contains(Self.finishedDetail(of: run, text: Self.childText)))
        // The Router still tells the host with one runSettled event, but it gives no mail for an in-band result.
        #expect(settled.correlationID == run.context?.completionToken)
        #expect(laterSettledEvents == 0)
        #expect(mailAnswers == 0)
    }

    @Test(
        "with the default settle period, a child that ends after the settle period gives its final message as mail")
    func childAfterTheSettlePeriodComesAsMail() async throws {
        let clock = ManualRunClock()
        let childGate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(
            script: Self.script(child: [.wait(childGate), .finalText(Self.childText)]), runClock: clock)
        defer { try? harness.delete() }
        let root = Self.makeRootSessionWithDefaultSettlePeriod(in: harness)
        let events = await root.streamSessionEvents()

        let answering = Task { try await root.respond(to: Self.rootPrompt) }
        // The one wait on the clock is the settle wait of the call: the gate holds the child.
        try #require(await clock.waitForSleepers(atLeast: 1, orEndOf: answering))
        clock.advance(by: Self.defaultSettlePeriod)
        let answer = try await answering.value
        let startAnswer = try #require(harness.runHarness.script.toolOutputs.first)
        let run = try await Self.childRun(in: harness, of: root)
        childGate.open()
        let settled = try await NestedRunTests.settlement(of: run, in: events)
        try await NestedRunTests.arrival(ofPromptContaining: Self.childText, in: harness.runHarness.script)
        let mailPrompt = try #require(harness.runHarness.script.prompts.last)
        await root.close()
        let detail = Self.finishedDetail(of: run, text: Self.childText)

        #expect(answer == Self.rootText)
        #expect(startAnswer.contains(Self.pendingMark))
        #expect(!startAnswer.contains(Self.childText))
        #expect(settled.detail == detail)
        #expect(mailPrompt.contains(detail))
    }

    @Test(
        "the final message holds the whole long text, emits runSettled, and the root answers it as mail")
    func longFinalMessageComesWholeAsMail() async throws {
        let longText = String(repeating: Self.childText + " ", count: Self.longTextCopies)
        let harness = try await AgentsToolHarness.make(
            script: Self.script(child: [.finalText(longText)]))
        defer { try? harness.delete() }
        let root = harness.makeRootSession(instructions: Self.rootKey)
        let events = await root.streamSessionEvents()

        #expect(try await root.respond(to: Self.rootPrompt) == Self.rootText)
        let startAnswer = try #require(harness.runHarness.script.toolOutputs.first)
        try #require(startAnswer.contains(Self.pendingMark), "The start answer was: \(startAnswer)")
        let settled = try await NestedRunTests.firstSettlement(in: events)
        let run = try await Self.childRun(in: harness, of: root)
        try await NestedRunTests.arrival(ofPromptContaining: Self.childText, in: harness.runHarness.script)
        let mailPrompt = try #require(harness.runHarness.script.prompts.last)
        let posts = try NestedRunTests.posts(of: run, in: root.recordingDirectory)
        await root.close()
        let detail = Self.finishedDetail(of: run, text: longText)

        #expect(longText.count > Self.oldDetailLimit)
        #expect(settled.detail == detail)
        #expect(settled.kind == .completed)
        #expect(posts.map(\.detail) == [detail])
        #expect(mailPrompt.contains(detail))
    }

    @Test("a failed run gives one final message with the reason")
    func failedRunGivesOneFinalMessage() async throws {
        let harness = try await AgentsToolHarness.make(
            script: Self.script(child: [.fail(ScriptedFailure.broken)]))
        defer { try? harness.delete() }
        let root = harness.makeRootSession(instructions: Self.rootKey)
        let events = await root.streamSessionEvents()

        #expect(try await root.respond(to: Self.rootPrompt) == Self.rootText)
        let run = try await Self.childRun(in: harness, of: root)
        _ = try await NestedRunTests.firstSettlement(in: events)
        let failureText = try #require(Self.modelFailureText(await run.finalState()))
        let posts = try NestedRunTests.posts(of: run, in: root.recordingDirectory)
        await root.close()

        #expect(posts.map(\.detail) == ["Agent code-reviewer (\(run.id)) failed: the model failed: \(failureText)."])
    }

    @Test("a cancelled run gives one final message that tells the cancel")
    func cancelledRunGivesOneFinalMessage() async throws {
        let childGate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(
            script: Self.script(child: [.wait(childGate), .finalText(Self.childText)]))
        defer { try? harness.delete() }
        let root = harness.makeRootSession(instructions: Self.rootKey)
        let events = await root.streamSessionEvents()

        #expect(try await root.respond(to: Self.rootPrompt) == Self.rootText)
        let run = try await Self.childRun(in: harness, of: root)
        await childGate.waitForArrival()
        await harness.runner.cancelRuns(caller: root.id)
        let state = await run.finalState()
        _ = try await NestedRunTests.settlement(of: run, in: events)
        let posts = try NestedRunTests.posts(of: run, in: root.recordingDirectory)
        await root.close()

        #expect(state == .cancelled)
        #expect(posts.map(\.detail) == ["Agent code-reviewer (\(run.id)) was cancelled."])
    }

    @Test("a final message that comes during an answer of the caller waits, and the next submission reads it")
    func finalMessageDuringCallerAnswerWaitsForNextSubmission() async throws {
        let rootGate = ScriptedGate()
        let childGate = ScriptedGate()
        let harness = try await AgentsToolHarness.make(
            script: Self.script(child: [.wait(childGate), .finalText(Self.childText)], rootGate: rootGate))
        defer { try? harness.delete() }
        let root = harness.makeRootSession(instructions: Self.rootKey)
        let events = await root.streamSessionEvents()

        let firstAnswer = Task { try await root.respond(to: Self.rootPrompt) }
        try #require(await rootGate.waitForArrival(orEndOf: firstAnswer))
        let run = try await Self.childRun(in: harness, of: root)
        let startAnswer = try #require(harness.runHarness.script.toolOutputs.first)
        try #require(startAnswer.contains(Self.pendingMark), "The start answer was: \(startAnswer)")
        await childGate.waitForArrival()
        childGate.open()
        _ = try await NestedRunTests.settlement(of: run, in: events)
        rootGate.open()
        let first = try await firstAnswer.value
        try await NestedRunTests.arrival(ofPromptContaining: Self.childText, in: harness.runHarness.script)
        let prompts = harness.runHarness.script.prompts
        await root.close()

        #expect(first == Self.rootText)
        #expect(prompts.count(where: { $0.contains(Self.childText) }) == 1)
        #expect(prompts.last?.contains(Self.childText) == true)
    }
}
