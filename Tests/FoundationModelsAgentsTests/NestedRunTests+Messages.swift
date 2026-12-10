@testable import FoundationModelsAgents
import FoundationModelsRouter
import Synchronization
import Testing

extension NestedRunTests {
    /// Pins the messages that a running child sends to its parent run with
    /// `send caller`: the Router gives each message to the parent as mail,
    /// the parent answers each message before it ends, `check agent` on the
    /// parent tells the last message of the child, and mail above
    /// `mailOnlyAnswerLimit` pauses the parent: it waits for its child, then
    /// ends with the paused outcome and the held result.
    ///
    /// The parent runs on the `standard` slot, and the child on the `flash`
    /// slot. The Router has no generation queue, thus one run can answer
    /// while the other waits on a gate.
    @Suite("Messages from a child")
    struct Messages {
        /// The mail id of each `runMessage` and `runSettled` output of the
        /// parent: the origin `.mail([id])` of the output.
        ///
        /// A class, because the observer and the test share it. A `Mutex`
        /// guards the ids, thus the `Sendable` conformance is
        /// compiler-checked.
        private final class ChildMailRecord: Sendable {
            /// The ids.
            private let state = Mutex<Set<MailID>>([])

            /// The ids.
            var ids: Set<MailID> {
                state.withLock { $0 }
            }

            /// Records the mail id of one output of a run event.
            ///
            /// - Parameter output: One output of the session of the parent.
            func observe(_ output: SessionOutput) {
                switch output.event {
                case .runMessage, .runSettled:
                    if case .mail(let ids) = output.origin {
                        state.withLock { $0.formUnion(ids) }
                    }
                default:
                    break
                }
            }
        }

        /// The agent of the temporary layer that starts the child.
        private static let parent = "message-parent"

        /// The agent of the temporary layer on the `flash` slot. Its `Agent`
        /// key gives it the agents tool, thus it can call `send caller`.
        private static let messenger = "messenger"

        /// The agent files of the temporary layer, by path.
        private static let agentFiles = [
            AgentDocumentPath.of(parent): """
                ---
                name: \(parent)
                description: Gives a part of a task to the messenger.
                tools: Agent
                ---

                You are a parent.
                """,
            AgentDocumentPath.of(messenger): """
                ---
                name: \(messenger)
                description: Does a part of a task, and tells its caller about it.
                model: flash
                tools: Agent
                ---

                You are a messenger.
                """
        ]

        /// The task prompt of the parent. It is also the key of its play.
        private static let parentKey = "messages-parent-key: divide the task"

        /// The prompt of the child. It is also the key of its play.
        private static let childKey = "messages-child-key: do the part"

        /// The final text of the child.
        private static let childText = "The part is done."

        /// The first message of the child.
        private static let firstMessage = "messages-first: half of the part is done"

        /// The second message of the child.
        private static let secondMessage = "messages-second: the part is almost done"

        /// The count of answers to mail in the play of the parent. Each test
        /// needs this count or fewer.
        private static let mailAnswerCount = 3

        /// The `mailOnlyAnswerLimit` of the session of the parent in the
        /// paused test: no answer that mail alone starts. An answer to mail
        /// alone counts toward the limit only when it starts a new background
        /// run, and the answers of the parent start no run.
        private static let pausedLimit = 0

        /// The steps of the parent: start the child, end the task answer
        /// with ``NestedRunTests/startedText``, then answer each mail with the
        /// text of its prompt.
        ///
        /// - Parameters:
        ///   - taskGate: Holds the task answer after the `start agent` call,
        ///     or `nil`.
        ///   - mailGate: Holds the first answer to mail before its reply, or
        ///     `nil`.
        /// - Returns: The play of the parent.
        private static func parentPlay(
            holdingTaskAt taskGate: ScriptedGate? = nil, holdingMailAt mailGate: ScriptedGate? = nil
        ) -> ScriptedAgentPlay {
            let task = [NestedRunTests.startStep(messenger, prompt: childKey)] + (taskGate.map { [.wait($0)] } ?? [])
            let mail = (mailGate.map { [.wait($0)] } ?? [])
                + [ScriptedAgentStep](repeating: .finalTextOfLastPrompt, count: mailAnswerCount)
            return ScriptedAgentPlay(key: parentKey, steps: task + [.finalText(NestedRunTests.startedText)] + mail)
        }

        /// A step of the child that sends `message` to its caller.
        ///
        /// - Parameter message: The text of the message.
        /// - Returns: The step.
        private static func send(_ message: String) -> ScriptedAgentStep {
            .agentsToolCall(AgentsToolArguments.sendCaller(message: message))
        }

        /// Makes the layer and the harness, starts the parent, and gives it
        /// to `body`. Then it deletes the harness and the layer.
        ///
        /// - Parameters:
        ///   - parentPlay: The play of the parent.
        ///   - childSteps: The steps of the child.
        ///   - mailOnlyAnswerLimit: The limit of answers that mail alone
        ///     starts in the session of each run.
        ///   - runEventObserver: The observer of the session events of each
        ///     run, or `nil` (the default) for no observer.
        ///   - body: Reads the parent and the script.
        /// - Returns: The value of `body`.
        /// - Throws: The error of the harness, of the start, or of `body`.
        private static func withParent<Value>(
            parentPlay: ScriptedAgentPlay = parentPlay(), childSteps: [ScriptedAgentStep],
            mailOnlyAnswerLimit: Int = SessionConfiguration.defaultMailOnlyAnswerLimit,
            runEventObserver: AgentEnvironment.RunEventObserver? = nil,
            body: (AgentRun, ScriptedAgentScript) async throws -> Value
        ) async throws -> Value {
            try await AgentRunHarness.withLayer(
                holding: agentFiles, plays: [parentPlay, ScriptedAgentPlay(key: childKey, steps: childSteps)],
                runEventObserver: runEventObserver
            ) { harness in
                let parent = try await harness.makeRunner(mailOnlyAnswerLimit: mailOnlyAnswerLimit)
                    .start(Self.parent, prompt: parentKey)
                return try await body(parent, harness.script)
            }
        }

        /// Gives the child of `parent`. Call it only after an event that
        /// tells that the child began: a child adds itself to the children of
        /// its parent before its answers start, thus before it can send a
        /// message or settle.
        ///
        /// - Parameter parent: The parent run.
        /// - Returns: The child.
        /// - Throws: The error of `#require` when the parent has no child.
        private static func child(of parent: AgentRun) throws -> AgentRun {
            try #require(parent.children.runs.first)
        }

        /// Gives the line that the Router puts in a prompt for the mail of
        /// `message` from `child`: "[tool] op (token) message, still running:
        /// text". The test finds the prompt of the message by this line. The
        /// run itself finds no mail by text.
        ///
        /// - Parameters:
        ///   - message: The text of the message.
        ///   - child: The child that sent it.
        /// - Returns: The mail line.
        /// - Throws: The error of `#require` when the child has no context.
        private static func mailLine(_ message: String, of child: AgentRun) throws -> String {
            let context = try #require(child.context)
            return "[\(context.tool)] \(context.op) (\(context.completionToken)) message, still running: \(message)"
        }

        /// Gives the position of the first prompt that holds `text`.
        ///
        /// - Parameters:
        ///   - text: The text that the prompt holds.
        ///   - script: The script that recorded the prompts.
        /// - Returns: The position.
        /// - Throws: The error of `#require` when no prompt holds `text`.
        private static func position(ofPromptHolding text: String, in script: ScriptedAgentScript) throws -> Int {
            try #require(script.prompts.firstIndex { $0.contains(text) })
        }

        /// Waits until `parent` recorded that it waits for its child after an
        /// answer, and that its report tells `message` as the last event of a
        /// child (``NestedRunTests/waitUntil(_:_:)``). Then it gives the
        /// report.
        ///
        /// - Parameters:
        ///   - message: The text of the message.
        ///   - parent: The parent run.
        /// - Returns: The report.
        /// - Throws: `CancellationError` when the test is cancelled.
        private static func waitingReport(telling message: String, of parent: AgentRun) async throws -> String {
            try await NestedRunTests.waitUntil(parent) { run in
                run.phase == .waitingForChildren && run.report.contains("message: \(message)")
            }
            return parent.report
        }

        /// `true` when `state` failed because the Router paused the mail.
        ///
        /// - Parameter state: The final state of a run.
        /// - Returns: `true` for that failure.
        private static func isPaused(_ state: AgentRunState) -> Bool {
            if case .failed(.mailDeliveryPaused) = state { return true }
            return false
        }

        /// Gives the text of the failure when `state` failed because the
        /// Router paused the mail: the description of the hold and the held
        /// results.
        ///
        /// - Parameter state: The final state of a run.
        /// - Returns: The text, or `nil` for each other state.
        private static func pausedText(of state: AgentRunState) -> String? {
            if case .failed(.mailDeliveryPaused(let text)) = state { return text }
            return nil
        }

        @Test(
            "a child that sends a message and ends at once: the parent answers the message and the final message, then ends")
        func messageThenEndAtOnce() async throws {
            try await Self.withParent(childSteps: [Self.send(Self.firstMessage), .finalText(Self.childText)]) {
                parent, script in
                let result = try await parent.result()
                let child = try Self.child(of: parent)
                let message = try Self.position(ofPromptHolding: Self.mailLine(Self.firstMessage, of: child), in: script)
                let final = try Self.position(ofPromptHolding: child.report, in: script)

                #expect(child.state == .finished(Self.childText))
                #expect(message <= final)
                #expect(result == script.prompts.last)
            }
        }

        @Test("a child that sends two messages: the parent answers both before it ends")
        func twoMessagesAreAnswered() async throws {
            let childSteps = [Self.send(Self.firstMessage), Self.send(Self.secondMessage), .finalText(Self.childText)]
            try await Self.withParent(childSteps: childSteps) { parent, script in
                let result = try await parent.result()
                let child = try Self.child(of: parent)
                let first = try Self.position(ofPromptHolding: Self.mailLine(Self.firstMessage, of: child), in: script)
                let second = try Self.position(ofPromptHolding: Self.mailLine(Self.secondMessage, of: child), in: script)
                let final = try Self.position(ofPromptHolding: child.report, in: script)

                #expect(first <= second)
                #expect(second <= final)
                #expect(result == script.prompts.last)
            }
        }

        @Test(
            "a message in the task turn of the parent waits until that answer ends, and the parent then answers it")
        func messageInTaskTurnWaitsForTheAnswer() async throws {
            let taskGate = ScriptedGate()
            let mailGate = ScriptedGate()
            let childGate = ScriptedGate()
            let messageArrived = ScriptedGate()
            // The phase of the parent at the end of each of its answers. The run records each event after its
            // observer gets it, thus at `.answered` the phase holds the `.submissionStarted` of that answer.
            let phasesAtAnswerEnd = CallRecord<AgentRunPhase>()
            try await Self.withParent(
                parentPlay: Self.parentPlay(holdingTaskAt: taskGate, holdingMailAt: mailGate),
                childSteps: [Self.send(Self.firstMessage), .wait(childGate), .finalText(Self.childText)],
                runEventObserver: { run, output in
                    guard run.agent.id == Self.parent else { return }
                    if case .runMessage = output.event {
                        messageArrived.open()
                    }
                    if case .answered = output.event {
                        phasesAtAnswerEnd.add(run.phase)
                    }
                }
            ) { parent, script in
                // The parent holds its task answer, thus it cannot end. The
                // test first requires that the child started and sent its
                // message, and only then waits for the event of the message.
                try #require(await taskGate.waitForArrival(orEndOf: parent))
                try script.requirePendingStarts()
                await childGate.waitForArrival()
                try script.requireMessageSentToCaller()
                // The session sends the `runMessage` output after the mail of
                // the message is in the queue. The task answer still holds.
                try await messageArrived.wait()
                let child = try Self.child(of: parent)
                let line = try Self.mailLine(Self.firstMessage, of: child)
                let heldInTaskTurn = script.prompts.contains { $0.contains(line) }
                taskGate.open()
                await mailGate.waitForArrival()
                let mailPrompt = script.prompts.last
                mailGate.open()
                childGate.open()
                let result = try await parent.result()

                #expect(!heldInTaskTurn)
                // The first answer is the task turn, the second the answer of the mail of the message.
                #expect(Array(phasesAtAnswerEnd.all.prefix(2)) == [.taskTurn, .answeringMail])
                #expect(mailPrompt?.contains(line) == true)
                #expect(
                    try Self.position(ofPromptHolding: line, in: script)
                        > Self.position(ofPromptHolding: Self.parentKey, in: script))
                #expect(result.contains(child.report))
                #expect(result == script.prompts.last)
            }
        }

        @Test(
            "message mail and the final message in two submissions: check agent tells the message while the child runs")
        func messageAndFinalMessageInTwoSubmissions() async throws {
            let childGate = ScriptedGate()
            try await Self.withParent(
                childSteps: [Self.send(Self.firstMessage), .wait(childGate), .finalText(Self.childText)]
            ) { parent, script in
                try #require(await childGate.waitForArrival(orEndOf: parent))
                try script.requireMessageSentToCaller()
                try await NestedRunTests.arrival(ofPromptContaining: Self.firstMessage, in: script)
                let child = try Self.child(of: parent)
                let line = try Self.mailLine(Self.firstMessage, of: child)
                let report = try await Self.waitingReport(telling: Self.firstMessage, of: parent)
                let token = try #require(child.context?.completionToken)
                childGate.open()
                let result = try await parent.result()
                let message = try Self.position(ofPromptHolding: line, in: script)
                let final = try Self.position(ofPromptHolding: child.report, in: script)

                #expect(report.hasPrefix("\(parent.subject) is still working."))
                #expect(report.hasSuffix("\nLast event of \(token): message: \(Self.firstMessage)"))
                #expect(!script.prompts[message].contains(child.report))
                #expect(message < final)
                #expect(result == script.prompts.last)
            }
        }

        /// The parent holds its task answer on a gate. The run event observer
        /// opens a second gate at the `runSettled` event of the parent. The
        /// mail of the final message is in the queue before that event, and
        /// the mail of the message before the final message. Thus both mails
        /// wait in the queue when the test opens the task gate, and one
        /// submission takes both.
        @Test(
            "message mail and the final message in one submission: one prompt holds both, and the parent then ends")
        func messageAndFinalMessageInOneSubmission() async throws {
            let taskGate = ScriptedGate()
            let settledGate = ScriptedGate()
            try await Self.withParent(
                parentPlay: Self.parentPlay(holdingTaskAt: taskGate),
                childSteps: [Self.send(Self.firstMessage), .finalText(Self.childText)],
                runEventObserver: { run, output in
                    if run.agent.id == Self.parent, case .runSettled = output.event {
                        settledGate.open()
                    }
                }
            ) { parent, script in
                // The parent holds its task answer, thus it cannot end. A
                // started child always settles, also when it fails.
                try #require(await taskGate.waitForArrival(orEndOf: parent))
                try script.requirePendingStarts()
                try await settledGate.wait()
                let child = try Self.child(of: parent)
                taskGate.open()
                let result = try await parent.result()
                let line = try Self.mailLine(Self.firstMessage, of: child)

                #expect(script.prompts.contains { $0.contains(line) && $0.contains(child.report) })
                #expect(result == script.prompts.last)
            }
        }

        /// The run event observer gives each session event of the parent to a
        /// ``ParentSessionWatch`` of the test. The observer runs before the
        /// parent reads the event, thus the watch of the test has each event
        /// that the parent read before it ended. The test reads no text of a
        /// prompt.
        @Test("each mail of the child has a terminal event by id before the parent ends")
        func eachChildMailHasATerminalBeforeTheParentEnds() async throws {
            let watch = ParentSessionWatch()
            let childMail = ChildMailRecord()
            try await Self.withParent(
                childSteps: [Self.send(Self.firstMessage), .finalText(Self.childText)],
                runEventObserver: { run, output in
                    guard run.agent.id == Self.parent else { return }
                    watch.observe(output)
                    childMail.observe(output)
                }
            ) { parent, _ in
                let result = try await parent.result()

                #expect(parent.state == .finished(result))
                #expect(childMail.ids.count == 2)
                #expect(watch.hasTerminal(forEachMailOfCalls: [], and: childMail.ids))
                #expect(watch.isEachCallClosed)
            }
        }

        @Test(
            "message mail above mailOnlyAnswerLimit pauses the parent: it waits for its child, then ends with the held result")
        func messagesAboveTheLimitPauseTheParent() async throws {
            try await Self.withParent(
                childSteps: [Self.send(Self.firstMessage), Self.send(Self.secondMessage), .finalText(Self.childText)],
                mailOnlyAnswerLimit: Self.pausedLimit
            ) { parent, script in
                let final = await parent.finalState()
                let child = try Self.child(of: parent)
                let firstLine = try Self.mailLine(Self.firstMessage, of: child)
                let secondLine = try Self.mailLine(Self.secondMessage, of: child)

                #expect(Self.isPaused(final))
                #expect(!script.prompts.contains { $0.contains(firstLine) })
                #expect(!script.prompts.contains { $0.contains(secondLine) })
                #expect(child.state == .finished(Self.childText))
                #expect(Self.pausedText(of: final)?.contains(Self.childText) == true)
            }
        }
    }
}
