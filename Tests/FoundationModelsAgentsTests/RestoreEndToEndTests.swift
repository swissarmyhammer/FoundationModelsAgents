import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Logging
import TelemetryTestSupport
import Testing
import ULID

/// The whole cold-resume path with the real Router and a scripted model: a
/// chain of three runs is cut in the middle, a second runner finds the
/// children on disk, restores them, and they finish.
@Suite("The restore of an interrupted chain, end to end")
struct RestoreEndToEndTests {
    private static let caller = "e2e-caller"
    private static let middle = "e2e-middle"
    private static let leaf = "e2e-leaf"

    private static let callerKey = "e2e-caller-key: start the middle"
    private static let middleKey = "e2e-middle-key: start the leaf"
    private static let leafKey = "e2e-leaf-key: do the work"
    private static let callerRestoredKey = "e2e-caller-restored-key"
    private static let middleRestoredKey = "e2e-middle-restored-key"
    private static let leafRestoredKey = "e2e-leaf-restored-key"

    /// The final text of the restored leaf.
    private static let leafResult = "e2e-leaf-result-text"

    /// The prompt of the one answer of the root session before a Router fork of it.
    private static let beforeForkPrompt = "e2e-root: answer once before the fork"

    /// The answer of the root session to ``beforeForkPrompt``.
    private static let beforeForkText = "e2e-root-before-fork-text"

    /// The files that ACPAgent writes in its own folder of each session at the start of the
    /// session, a fork too, with no `index.md`: the tag of the session and the record of its agent.
    private static let hostFiles = [
        "session-tag": "e2e-fork-session-tag",
        "session-agent.json": #"{"agent":"e2e-caller"}"#,
    ]

    /// The client that asks for the Router fork of the root session.
    private static let forkClient = "e2e-fork-client"

    private static let agentFiles = [
        AgentDocumentPath.of(caller): """
            ---
            name: \(caller)
            description: Starts the middle agent.
            tools: Agent
            ---

            $ARGUMENTS
            """,
        AgentDocumentPath.of(middle): """
            ---
            name: \(middle)
            description: Starts the leaf agent.
            tools: Agent
            ---

            $ARGUMENTS
            """,
        AgentDocumentPath.of(leaf): """
            ---
            name: \(leaf)
            description: Does the work.
            ---

            $ARGUMENTS
            """,
    ]

    /// A chain that was cut: the harness whose sessions the test never closed.
    private struct Cut {
        let harness: AgentsToolHarness
        let rootID: ULID
        let directory: RouterSessionDirectory
        let layer: TemporaryLayer
        /// Holds the restored leaf of a continuing chain. A test opens it to let that leaf finish.
        /// The leaf of the first life does not get to this gate: it waits on a gate of the first
        /// life that no test opens.
        let leafGate: ScriptedGate
        /// Holds the restored leaf, for a test that cancels it.
        let restoredLeafGate: ScriptedGate
        /// The folder of the recording of the middle session.
        let middleFolder: URL?
        /// The recording root that holds the folder of each session of the chain.
        let recordingRoot: URL
        /// The session id of the caller run, the child of the root session.
        let callerID: ULID
        /// The session id of the middle run.
        let middleID: ULID
        /// The session id of the leaf run.
        let leafID: ULID
        /// The path of the middle agent file in the layer.
        let layerAgentFile: String
    }

    /// The restored runs of the chain.
    private struct Restored {
        let caller: AgentRun
        let middle: AgentRun
        let leaf: AgentRun
    }

    /// Runs the chain until the leaf waits on its gate. The test does not close the
    /// sessions and does not stop the runner, as a crash leaves them: the journals hold
    /// the runs as orphans.
    ///
    /// The cut is a real stop. The leaf of the first life waits on a gate of the first life that
    /// no test opens, thus the first life does not run beside the second life in the same
    /// Router, with the same session ids. Before the call returns, the caller and the middle of
    /// the first life ended their first answers (a middle that `firstMiddleGate` holds stays in
    /// its answer), thus the first life writes no record while the restore reads the records.
    ///
    /// Each wait of the call ends at an event or at the end of a run: the wait for the prompt of
    /// the leaf also ends at the first result of a run in the root session, which comes when the
    /// chain ends before the leaf.
    ///
    /// - Parameters:
    ///   - holdRestoredLeaf: `true` when the restored leaf waits on a gate.
    ///   - continuing: `true` for plays that go on in the second life with the recorded first
    ///     prompt, as `restoreInterrupted` restores it.
    ///   - orderlyQuit: `true` to suspend every session, stop the runner, and close the root
    ///     session, as the host does on a normal quit.
    ///   - logger: The logger of each run of the two lives, or `nil` (the default) for a new
    ///     logger for each run.
    ///   - restoredCallerGate: Holds the answer of the restored caller to its resume prompt, or
    ///     `nil` for no hold.
    ///   - firstMiddleGate: Holds the first answer of the middle, only in its first life, or `nil`
    ///     for no hold. Not with `restoredMiddleGate`.
    ///   - restoredMiddleGate: Holds the answer of the restored middle to its resume prompt, or
    ///     `nil` for no hold. Not with `firstMiddleGate`.
    ///   - forkingRoot: `true` when the chain starts in a Router fork of the root session
    ///     (``chainRoot(of:in:forking:)``). Then ``Cut/rootID`` is the id of the fork.
    /// - Returns: The cut chain.
    /// - Throws: The error of the setup.
    private static func cutChain(
        holdRestoredLeaf: Bool = false, orderlyQuit: Bool = false, continuing: Bool = false,
        logger: Logger? = nil, restoredCallerGate: ScriptedGate? = nil, firstMiddleGate: ScriptedGate? = nil,
        restoredMiddleGate: ScriptedGate? = nil, forkingRoot: Bool = false
    ) async throws -> Cut {
        // The play of the first-life middle gate has its own steps for the second life, thus it
        // cannot also hold the restored middle at a gate.
        precondition(
            firstMiddleGate == nil || restoredMiddleGate == nil,
            "cutChain takes firstMiddleGate or restoredMiddleGate, not both")
        let leafGate = ScriptedGate()
        let restoredLeafGate = ScriptedGate()
        // No test opens this gate: the first life stops here.
        let firstLifeLeafGate = ScriptedGate()
        let layer = try TemporaryLayer.make(holding: agentFiles)
        // A restored session also matches the play of its first prompt, thus the plays of the
        // restored sessions come first.
        let spare: [ScriptedAgentStep] = continuing ? [.finalTextOfLastPrompt, .finalTextOfLastPrompt, .finalTextOfLastPrompt] : []
        // A fork copies the answer of its source before the cut, thus the fork plays the next step.
        let rootPlay = ScriptedAgentPlay(
            key: NestedRunTests.rootKey,
            steps: (forkingRoot ? [.finalText(beforeForkText)] : [])
                + [NestedRunTests.startStep(caller, prompt: callerKey), .finalText(NestedRunTests.rootText)])
        let callerPlay = ScriptedAgentPlay(
            key: callerKey,
            steps: NestedRunTests.parentPlay(callerKey, children: [(middle, middleKey)]).steps
                + (restoredCallerGate.map { [.wait($0)] } ?? []) + spare)
        let middlePlay = ScriptedAgentPlay(
            key: middleKey,
            steps: firstMiddleGate.map { gate in
                [NestedRunTests.startStep(leaf, prompt: leafKey), .waitInFirstLife(gate), .finalText(NestedRunTests.startedText),
                 .finalTextOfLaterPrompts] + spare
            } ?? NestedRunTests.parentPlay(middleKey, children: [(leaf, leafKey)]).steps
                + (restoredMiddleGate.map { [.wait($0)] } ?? []) + spare)
        let leafPlay = ScriptedAgentPlay(
            key: leafKey, steps: [.waitInFirstLife(firstLifeLeafGate), .wait(leafGate), .finalText(continuing ? leafResult : "lost")]
                + (continuing ? [.finalText(leafResult)] : []))
        let script: ScriptedAgentScript
        if continuing {
            script = ScriptedAgentScript([
                rootPlay, callerPlay, middlePlay, leafPlay,
            ])
        } else {
            // A restored session also matches the play of its first prompt, thus the plays of
            // the restored sessions come first.
            script = ScriptedAgentScript([
                ScriptedAgentPlay(
                    key: leafRestoredKey,
                    steps: (holdRestoredLeaf ? [.wait(restoredLeafGate)] : []) + [.finalText(leafResult)]),
                ScriptedAgentPlay(
                    key: callerRestoredKey, steps: [.finalText("caller-resumed")] + Array(repeating: .finalTextOfLastPrompt, count: 3)),
                ScriptedAgentPlay(
                    key: middleRestoredKey, steps: [.finalText("middle-resumed")] + Array(repeating: .finalTextOfLastPrompt, count: 3)),
                rootPlay, callerPlay, middlePlay, leafPlay,
            ])
        }
        let harness = try await AgentsToolHarness.make(
            script: script, registry: AgentRegistry(layers: [layer.layer], watchService: nil), telemetry: HarnessTelemetry(logger: logger))
        let source = harness.makeRootSession(instructions: NestedRunTests.rootKey)
        let root = try await chainRoot(of: source, in: harness, forking: forkingRoot)
        let rootEvents = await root.streamSessionEvents()
        _ = try await root.respond(to: NestedRunTests.rootPrompt)
        try #require(await arrivalOfLeafPrompt(in: script, orFirstResultIn: rootEvents), "the chain ended before the leaf")
        let callerRun = try await NestedRunTests.onlyRun(of: harness.runner, caller: root.id)
        let middleRun = try await NestedRunTests.onlyRun(of: harness.runner, caller: callerRun.id)
        let leafRun = try await NestedRunTests.onlyRun(of: harness.runner, caller: middleRun.id)
        try #require(await firstLifeLeafGate.waitForArrival(orEndOf: leafRun))
        try await waitForChildren(of: callerRun)
        if firstMiddleGate == nil {
            try await waitForChildren(of: middleRun)
        }
        // A fork records inside the folder of its source, thus the recording root is the folder
        // that holds the folder of the source.
        let folder = source.recordingDirectory.deletingLastPathComponent()
        if orderlyQuit {
            for session in [root, callerRun.heldSession, middleRun.heldSession, leafRun.heldSession].compactMap(\.self) {
                session.suspend()
            }
            await harness.runner.stop()
            await root.close()
        }
        let directory = RouterSessionDirectory(folderWatcher: TestFolderWatcher.shared)
        await directory.useRecordingRoots { [folder] }
        return Cut(
            harness: harness, rootID: root.id, directory: directory, layer: layer, leafGate: leafGate, restoredLeafGate: restoredLeafGate,
            middleFolder: middleRun.recordingDirectory, recordingRoot: folder, callerID: callerRun.id, middleID: middleRun.id, leafID: leafRun.id, layerAgentFile: AgentDocumentPath.of(middle))
    }

    /// Waits until the model got the prompt of the leaf, or until the root session got the first
    /// result of a run, or until the events of the root session end. The root session starts the
    /// caller, thus that result comes when the chain ends before the leaf.
    ///
    /// - Parameters:
    ///   - script: The script that records the prompts.
    ///   - rootEvents: The session events of the root session, from before its prompt.
    /// - Returns: `true` when the model got the prompt of the leaf.
    /// - Throws: `CancellationError` when the test is cancelled.
    private static func arrivalOfLeafPrompt(
        in script: ScriptedAgentScript, orFirstResultIn rootEvents: AsyncStream<SessionOutput>
    ) async throws -> Bool {
        let reached = ScriptedGate()
        Task {
            await script.waitForPrompt(containing: leafKey)
            reached.open()
        }
        Task {
            // The close of the root session also ends the events. The wait then has nothing more
            // to wait for.
            for await output in rootEvents {
                if case .runSettled = output.event { break }
            }
            reached.open()
        }
        try await reached.wait()
        return script.prompts.contains { $0.contains(leafKey) }
    }

    /// Waits until `run` ended its first answer and waits for its children, or until `run` ends.
    ///
    /// - Parameter run: A run of the first life that started one child.
    /// - Throws: The error of `#require` when the run ended first, or `CancellationError` when the
    ///   test is cancelled.
    private static func waitForChildren(of run: AgentRun) async throws {
        try await NestedRunTests.waitUntil(run) { $0.phase == .waitingForChildren }
        try #require(run.phase == .waitingForChildren, "the run \(run.id) ended before it waited for its child")
    }

    /// The session that starts the chain: `source` itself, or a Router fork of it.
    ///
    /// The fork is the fork of a host (`RouterSessionDirectory.fork(_:)`): the directory of the
    /// router builds it with the tools of the source and registers it with the source as its
    /// parent. The source answers one time first, because the fork is cut at the last completed
    /// turn of the source.
    ///
    /// - Parameters:
    ///   - source: The root session of the harness.
    ///   - harness: The harness, whose router holds the session directory.
    ///   - forking: `true` for a fork of `source`.
    /// - Returns: The session that gets the root prompt.
    /// - Throws: The error of the answer, of the fork, or of `#require` when the directory has no
    ///   live fork.
    private static func chainRoot(
        of source: any RoutedSession, in harness: AgentsToolHarness, forking: Bool
    ) async throws -> any RoutedSession {
        guard forking else { return source }
        _ = try await source.respond(to: beforeForkPrompt)
        let directory = harness.runHarness.router.sessionDirectory
        let summary = try await directory.fork(
            SessionForkRequest(sourceID: source.id, cut: .lastCompletedTurn, forker: .user(clientID: forkClient)))
        return try #require(directory.session(id: summary.id))
    }

    /// The unended children of `parent`, as a host selects them.
    private static func selected(under parent: ULID, in directory: RouterSessionDirectory) async throws
        -> [RecordedChild]
    {
        AgentRunRestore.select(children: try await directory.recordedChildren(of: parent))
    }

    /// The claims of the restore of the caller `parent`, for its selected children.
    private static func claims(of parent: ULID, children: [RecordedChild], in directory: RouterSessionDirectory)
        async throws -> Set<RunKey>
    {
        AgentRunRestore.claims(for: children, statuses: try await directory.runStatuses(of: parent))
    }

    /// Restores the chain with the real Router, caller first, every run deferred.
    ///
    /// - Parameters:
    ///   - cut: The cut chain.
    ///   - runner: The runner that restores the runs.
    /// - Returns: The restored runs, not started.
    private static func restoreChain(_ cut: Cut, with runner: AgentRunner) async throws -> Restored {
        let directory = cut.directory
        let first = try #require(try await selected(under: cut.rootID, in: directory).first)
        let second = try #require(try await selected(under: first.sessionID, in: directory).first)
        let third = try #require(try await selected(under: second.sessionID, in: directory).first)
        let callerClaims = try await claims(of: first.sessionID, children: [second], in: directory)
        let middleClaims = try await claims(of: second.sessionID, children: [third], in: directory)
        let callerRun = try await runner.restore(
            first, prompt: callerRestoredKey, deferStart: true, claiming: callerClaims)
        let middleRun = try await runner.restore(
            second, prompt: middleRestoredKey, deferStart: true, claiming: middleClaims)
        let leafRun = try await runner.restore(third, prompt: leafRestoredKey, deferStart: true)
        return Restored(caller: callerRun, middle: middleRun, leaf: leafRun)
    }

    /// Makes the runner of the second life, with the real directory as the mark, and with the
    /// recording root of the chain, as a host sets it.
    private static func secondRunner(_ cut: Cut) -> AgentRunner {
        let directory = cut.directory
        let runHarness = cut.harness.runHarness
        let environment = runHarness.environment(
            maxDepth: 4,
            sessionEnding: { try await directory.markEnded($0, reason: $1) })
        return AgentRunner(registry: runHarness.registry, environment: environment.withRecordingRoot(cut.recordingRoot))
    }

    /// The reads of the restore over the real recordings, with no first prompt from the Router
    /// for the session `hidden`.
    ///
    /// The Router records the first prompt of a session only when the pump of the session takes
    /// the mail of the prompt. A kill after the announcement of the run and before that take
    /// leaves the session with its `index.md` and with no first prompt. No seam holds the pump
    /// before the take, thus the source hides the prompt that the Router recorded. That is the
    /// state on disk of such a kill.
    ///
    /// - Parameters:
    ///   - hidden: The session whose Router prompt the source hides.
    ///   - cut: The cut chain.
    /// - Returns: The source.
    private static func sourceWithoutRouterPrompt(of hidden: ULID, in cut: Cut) -> RestoreSource {
        var source = RestoreSource(directory: cut.directory, recordingRoot: cut.recordingRoot)
        let realChildren = source.recordedChildren
        let realFirstPrompt = source.firstPrompt
        source.recordedChildren = { session in
            try await realChildren(session).map { child in
                child.sessionID == hidden ? child.withFirstPrompt(nil) : child
            }
        }
        source.firstPrompt = { session in session == hidden ? nil : try await realFirstPrompt(session) }
        return source
    }

    /// `true` when the recording of `run` holds the event that the Router writes for a restore
    /// whose instructions differ from the recorded instructions of the session.
    ///
    /// The instructions of a run hold its task prompt as `$ARGUMENTS`. Thus a restore with
    /// another prompt, or with no prompt, writes the event, and a restore with the task prompt
    /// of the first life writes none.
    ///
    /// - Parameter run: A restored run.
    /// - Returns: `true` when the restore changed the instructions.
    /// - Throws: The error of `#require` when the run has no recording, or the error of the read.
    private static func restoreChangedInstructions(of run: AgentRun) throws -> Bool {
        let folder = try #require(run.recordingDirectory)
        let transcript = try String(contentsOf: folder.appending(path: "transcript.jsonl"), encoding: .utf8)
        return transcript.contains(RestoredSession.instructionsDivergencePhrase)
    }

    @Test("a crash cuts the chain; the restore finishes it, completes the original calls, and marks it ended")
    func chainRestoresAndEnds() async throws {
        let cut = try await Self.cutChain()
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let restored = try await Self.restoreChain(cut, with: Self.secondRunner(cut))
        restored.leaf.resume()
        restored.middle.resume()
        restored.caller.resume()

        let result = try await restored.caller.result()
        let callerStatuses = try await cut.directory.runStatuses(of: restored.caller.id)
        let middleStatuses = try await cut.directory.runStatuses(of: restored.middle.id)
        let leftOver = try await Self.selected(under: cut.rootID, in: cut.directory)

        #expect(result.contains(Self.leafResult))
        #expect(callerStatuses.values.contains(.completed(.succeeded)))
        #expect(middleStatuses.values.contains(.completed(.succeeded)))
        #expect(!callerStatuses.values.contains(.completed(.lost)))
        #expect(leftOver.isEmpty)
    }

    @Test("every restored run is marked ended as finished")
    func restoredRunsAreMarkedFinished() async throws {
        let cut = try await Self.cutChain()
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let restored = try await Self.restoreChain(cut, with: Self.secondRunner(cut))
        restored.leaf.resume()
        restored.middle.resume()
        restored.caller.resume()
        _ = try await restored.caller.result()

        let reasons = try await [restored.caller, restored.middle, restored.leaf].asyncMap {
            try await cut.directory.endMarker(of: $0.id)?.reason
        }

        #expect(reasons == [.finished, .finished, .finished])
    }

    /// The result mail of a restored child comes before the end of the child, and the child has
    /// no open call in the session of its caller. The hooks hold the child until the caller answered
    /// the mail and used the `workEnded` after that answer, the last event that gives an idle check.
    ///
    /// No wait of the test reads a clock. The wait for the first answer also ends when the middle
    /// ends. The leaf sends `childEnded` to the signals of the middle before its final state is
    /// given, thus after that final state the test cancels the middle: the cancel comes after
    /// `childEnded` in the same signals, and the middle reads them in order. A middle that makes its
    /// idle check on `childEnded` finishes before it reads the cancel. A middle that makes no such
    /// check ends as cancelled, and the test fails at once and does not wait.
    @Test("a caller that answers the result of a restored child before the child ends still finishes")
    func callerAnswersBeforeTheRestoredChildEnds() async throws {
        let cut = try await Self.cutChain()
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let restored = try await Self.restoreChain(cut, with: Self.secondRunner(cut))
        let firstAnswer = ScriptedGate()
        let resultAnswer = ScriptedGate()
        restored.middle.install(
            AgentRunIdleHooks(afterEvent: { [weak middle = restored.middle] event in
                guard let middle else { return }
                switch event {
                case .answered:
                    firstAnswer.open()
                case .workEnded:
                    let mail = middle.mailedUserTypeMail.map(\.id)
                    if mail.count > 1, middle.sessionWatch.hasTerminal(forEachMailOfCalls: [], and: mail) {
                        resultAnswer.open()
                    }
                default:
                    break
                }
            }))
        restored.leaf.install(AgentRunIdleHooks(afterResultMail: { try? await resultAnswer.wait() }))

        restored.middle.resume()
        try await firstAnswer.wait(orEndOf: restored.middle)
        restored.leaf.resume()
        let leafFinal = await restored.leaf.finalState()
        restored.middle.cancel()
        let middleFinal = await restored.middle.finalState()

        #expect(leafFinal == .finished(Self.leafResult))
        #expect(middleFinal != .cancelled, "the middle made no idle check after the end of the leaf")
        #expect(try await restored.middle.result().contains(AgentsToolText.claimedResultWake))
    }

    @Test("a user cancel marks the run ended, and it is not restored again")
    func userCancelIsNotRestored() async throws {
        let cut = try await Self.cutChain(holdRestoredLeaf: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let restored = try await Self.restoreChain(cut, with: Self.secondRunner(cut))
        restored.leaf.resume()
        try #require(await cut.restoredLeafGate.waitForArrival(orEndOf: restored.leaf))

        restored.leaf.cancel()
        _ = await restored.leaf.finalState()
        let marker = try await cut.directory.endMarker(of: restored.leaf.id)
        let left = try await Self.selected(under: restored.middle.id, in: cut.directory)

        #expect(marker?.reason == .cancelled)
        #expect(left.isEmpty)
    }

    @Test("a child that cannot be restored ends its claim as lost in the journal of the live caller")
    func unrestorableChildEndsClaimLost() async throws {
        let cut = try await Self.cutChain()
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let runner = Self.secondRunner(cut)
        let directory = cut.directory
        let first = try #require(try await Self.selected(under: cut.rootID, in: directory).first)
        let second = try #require(try await Self.selected(under: first.sessionID, in: directory).first)
        let claims = try await Self.claims(of: first.sessionID, children: [second], in: directory)
        let callerRun = try await runner.restore(first, prompt: Self.callerRestoredKey, deferStart: true, claiming: claims)
        let broken = RecordedChild(
            sessionID: second.sessionID, agentID: "no-such-agent", agentName: nil,
            parentSessionId: second.parentSessionId, parentToolCallId: second.parentToolCallId, ended: nil)

        await #expect(throws: AgentRunRestoreError.unknownAgent("no-such-agent")) {
            try await runner.restore(broken, prompt: Self.middleRestoredKey, deferStart: true)
        }
        await callerRun.heldSession?.close()
        let statuses = try await directory.runStatuses(of: first.sessionID)

        #expect(statuses.values.contains(.completed(.lost)))
    }


    @Test("after an orderly quit, the runs are orphans in the journal and have no ended marker")
    func orderlyQuitLeavesOrphansUnended() async throws {
        let cut = try await Self.cutChain(orderlyQuit: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let first = try #require(try await Self.selected(under: cut.rootID, in: cut.directory).first)
        let rootStatuses = try await cut.directory.runStatuses(of: cut.rootID)

        #expect(first.ended == nil)
        #expect(rootStatuses.values.contains(.orphaned))
        #expect(!rootStatuses.values.contains(.completed(.succeeded)))
        #expect(!rootStatuses.values.contains(.completed(.cancelled)))
    }

    @Test("after an orderly quit, the restore finishes the chain and completes the original calls")
    func orderlyQuitRestoresAndCompletesCalls() async throws {
        let cut = try await Self.cutChain(orderlyQuit: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let restored = try await Self.restoreChain(cut, with: Self.secondRunner(cut))
        restored.leaf.resume()
        restored.middle.resume()
        restored.caller.resume()

        let result = try await restored.caller.result()
        let callerStatuses = try await cut.directory.runStatuses(of: restored.caller.id)
        let middleStatuses = try await cut.directory.runStatuses(of: restored.middle.id)

        #expect(result.contains(Self.leafResult))
        #expect(callerStatuses.values.contains(.completed(.succeeded)))
        #expect(middleStatuses.values.contains(.completed(.succeeded)))
    }

    @Test("cancelRuns of a caller marks its restored runs as cancelled, and they are not restored again")
    func cancelRunsMarksCancelled() async throws {
        let cut = try await Self.cutChain(holdRestoredLeaf: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let runner = Self.secondRunner(cut)
        let restored = try await Self.restoreChain(cut, with: runner)
        restored.leaf.resume()
        try #require(await cut.restoredLeafGate.waitForArrival(orEndOf: restored.leaf))

        await runner.cancelRuns(caller: restored.middle.id)
        let marker = try await cut.directory.endMarker(of: restored.leaf.id)
        let left = try await Self.selected(under: restored.middle.id, in: cut.directory)

        #expect(marker?.reason == .cancelled)
        #expect(left.isEmpty)
    }

    // MARK: - The facade

    @Test("restoreInterrupted restores a crashed chain in tree order, unstarted, and resumeAll finishes it")
    func facadeRestoresChain() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let runner = Self.secondRunner(cut)

        let report = await runner.restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)
        let callerRun = try #require(report.restored.first)
        let states = report.restored.map(\.state)
        report.resumeAll()
        cut.leafGate.open()
        let result = try await callerRun.result()

        #expect(report.restored.count == 3)
        #expect(report.restored.map(\.agent.id) == [Self.caller, Self.middle, Self.leaf])
        #expect(report.failed.isEmpty, "\(report.failed)")
        #expect(states.allSatisfy { $0 == .running })
        let middleResult = try await report.restored[1].result()
        #expect(result.contains("e2e-middle"))
        #expect(middleResult.contains(Self.leafResult), "got: \(middleResult)")
    }

    @Test("a second restoreInterrupted for the same caller restores nothing")
    func facadeSecondCallRestoresNothing() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let runner = Self.secondRunner(cut)
        let first = await runner.restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)

        let second = await runner.restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)

        #expect(first.restored.count == 3)
        #expect(second.restored.isEmpty)
        #expect(second.failed.isEmpty)
    }

    @Test("a child whose agent definition is gone is failed, with its descendant, and the caller restores")
    func facadeFailsChildWithoutDefinition() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        try cut.layer.remove(cut.layerAgentFile)
        try await cut.harness.runHarness.registry.reload()
        let runner = Self.secondRunner(cut)

        let report = await runner.restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)

        #expect(report.restored.map(\.agent.id) == [Self.caller])
        #expect(report.failed.map(\.isDescendantOfFailed) == [false, true])
        #expect(report.failed.last?.reason == FailedChild.ancestorReason)
    }

    /// The Router passes over an `index.md` that does not read (Router a6830069), thus the
    /// list of the children does not fail. The tree load of the child above the damaged record
    /// reads that record, thus the restore of that child fails, and the report names the cause.
    ///
    /// The Router writes the `index.md` of a session again at the end of each answer. Thus the
    /// test waits for the end of the first answer of the middle run before it damages the file.
    @Test("a corrupt record fails the restore of the child above it; the report says so, and the call does not throw")
    func facadeReportsCorruptRecording() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let middleRun = try await NestedRunTests.onlyRun(of: cut.harness.runner, caller: cut.callerID)
        try await NestedRunTests.waitUntil(middleRun) { run in
            !run.answers.isAnswerOpen && run.answers.lastReply == NestedRunTests.startedText
        }
        let folder = try #require(cut.middleFolder)
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where file.lastPathComponent == "index.md" {
            try Data([0xFF, 0xFE, 0x00, 0xC3, 0x28, 0x0A]).write(to: file)
        }
        let runner = Self.secondRunner(cut)

        let report = await runner.restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)

        #expect(report.restored.isEmpty)
        #expect(report.failed.map(\.child.sessionID) == [cut.callerID])
        #expect(report.failed.first?.reason.contains("indexUnreadable") == true)
    }

    @Test("a status read that fails goes in the report, and the restore goes on without claims")
    func facadeReportsUnreadableStatuses() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        struct StatusFailed: Error {}
        let middleID = cut.middleID
        var source = RestoreSource(directory: cut.directory, recordingRoot: cut.recordingRoot)
        let realStatuses = source.runStatuses
        source.runStatuses = { session in
            if session == middleID { throw StatusFailed() }
            return try await realStatuses(session)
        }
        let runner = Self.secondRunner(cut)

        let report = await runner.restoreInterrupted(
            of: cut.rootID, caller: nil, source: source)

        #expect(report.unreadable[middleID] != nil)
        #expect(report.restored.count == 3)
    }

    @Test("a child cut in the middle of its first submission is restored with its recorded prompt")
    func facadeRestoresChildCutInItsFirstSubmission() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let runner = Self.secondRunner(cut)

        let report = await runner.restoreInterrupted(of: cut.rootID, caller: nil, directory: cut.directory)
        let leaf = try #require(report.restored.last)
        let instructions = try AgentRunTests.instructions(of: leaf)

        #expect(report.failed.isEmpty, "\(report.failed)")
        #expect(leaf.agent.id == Self.leaf)
        #expect(instructions.contains(Self.leafKey))
        report.resumeAll()
        cut.leafGate.open()
        let rootResult = try await report.restored[0].result()
        #expect(rootResult.contains("e2e-middle"), "got: \(rootResult)")
    }

    @Test("a child with no recorded task prompt and no host prompt is failed, and its claim ends as lost")
    func facadeFailsChildWithoutPrompt() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        // A real child has the task prompt record of its run, and the Router records the prompt
        // when its pump takes the mail. The source hides both records of the leaf.
        let leafID = cut.leafID
        var source = RestoreSource(directory: cut.directory, recordingRoot: cut.recordingRoot)
        let realChildren = source.recordedChildren
        source.recordedChildren = { session in
            try await realChildren(session).map { child in
                child.sessionID == leafID ? child.withFirstPrompt(nil) : child
            }
        }
        source.firstPrompt = { _ in nil }
        let realTaskPrompt = source.taskPrompt
        source.taskPrompt = { session in session == leafID ? nil : try await realTaskPrompt(session) }
        let runner = Self.secondRunner(cut)

        let report = await runner.restoreInterrupted(of: cut.rootID, caller: nil, source: source)

        #expect(report.restored.map(\.agent.id) == [Self.caller, Self.middle])
        #expect(report.failed.map(\.reason) == [FailedChild.promptNotRecordedReason])
        #expect(report.failed.first?.isDescendantOfFailed == false)
        let middleStatuses = try await cut.directory.runStatuses(of: cut.middleID)
        #expect(middleStatuses.values.contains(.completed(.lost)))
    }

    // MARK: - Two lives in one Router

    /// The restored leaf and the leaf of the first life have the same session id in the directory
    /// of one Router. The first-life leaf waits on its gate of the first life. The test cancels it
    /// after the restore: the cancel ends the wait on that gate, and the run closes its session
    /// before it gives its final state. That close must not remove the entry of the restored leaf
    /// (Router 780951e4).
    @Test("the close of a first-life session after the restore keeps the restored session in the directory")
    func firstLifeCloseKeepsTheRestoredEntry() async throws {
        let cut = try await Self.cutChain()
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let restored = try await Self.restoreChain(cut, with: Self.secondRunner(cut))
        let firstLeaf = try #require(await cut.harness.runner.run(id: cut.leafID))
        let directory = cut.harness.runHarness.router.sessionDirectory
        let restoredSession = try #require(restored.leaf.heldSession) as AnyObject
        try #require(directory.session(id: cut.leafID).map { $0 as AnyObject } === restoredSession)

        firstLeaf.cancel()
        _ = await firstLeaf.finalState()

        #expect(directory.session(id: cut.leafID).map { $0 as AnyObject } === restoredSession)
    }

    // MARK: - A Router fork

    /// The case of ACPAgent `aLauncherRestoreOfAForkRestoresTheChildOfTheFork`: the chain starts
    /// in a Router fork of the root session, and the host restores the fork by its own id. The
    /// directory has the fork with the root session as its parent, unlike a plain root.
    @Test("the restore of a Router fork by its id restores the chain of the fork, and resumeAll finishes it")
    func forkRestoreFinishesTheChain() async throws {
        let cut = try await Self.cutChain(continuing: true, forkingRoot: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let report = await Self.secondRunner(cut).restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)
        let callerRun = try #require(report.restored.first)
        report.resumeAll()
        cut.leafGate.open()
        let result = try await callerRun.result()

        #expect(report.restored.map(\.id) == [cut.callerID, cut.middleID, cut.leafID], "\(report.failed)")
        #expect(callerRun.caller == cut.rootID)
        #expect(result.contains("e2e-middle"), "got: \(result)")
    }

    /// The close path of the ACPAgent launcher after the restore of a fork: no run is resumed,
    /// the close of the fork cancels the runs of the fork (`cancelRuns(caller:)`), and the stop
    /// of the runner ends the others. Each restored run must end.
    @Test("a close of a restored Router fork with no resume ends every restored run")
    func forkRestoreThenCloseEndsEveryRun() async throws {
        let cut = try await Self.cutChain(continuing: true, forkingRoot: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let runner = Self.secondRunner(cut)
        let report = await runner.restoreInterrupted(of: cut.rootID, caller: nil, directory: cut.directory)

        await runner.cancelRuns(caller: cut.rootID)
        await runner.stop()
        let finals = await report.restored.asyncMap { await $0.finalState() }

        #expect(finals == [.cancelled, .cancelled, .cancelled], "\(report.failed)")
    }

    /// A host keeps files of its own in a direct folder of the recording root that is named by
    /// the id of a fork, with no `index.md`: ACPAgent writes ``hostFiles`` there at the start of
    /// each session, a fork too, and the recording of a fork sits in the folder of its source.
    /// That folder must not hide the recorded fork from the restore of the fork by its id.
    @Test("a host folder named by the id of a fork, with no index.md, does not hide the chain of the fork")
    func hostFolderOfAForkDoesNotHideItsChain() async throws {
        let cut = try await Self.cutChain(continuing: true, forkingRoot: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let hostFolder = cut.recordingRoot.appendingPathComponent(cut.rootID.description, isDirectory: true)
        try FileManager.default.createDirectory(at: hostFolder, withIntermediateDirectories: true)
        for (name, text) in Self.hostFiles {
            try Data(text.utf8).write(to: hostFolder.appendingPathComponent(name))
        }

        // The lookup of a host that restores the fork by its id (ACPAgent
        // `restoreSessionForDirectory(id:)`) reads the summary of the fork first.
        let summary = try await cut.directory.summary(of: cut.rootID)
        let report = await Self.secondRunner(cut).restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)

        #expect(summary?.kind == .fork)
        #expect(
            report.restored.map(\.id) == [cut.callerID, cut.middleID, cut.leafID],
            "failed: \(report.failed), unreadable: \(report.unreadable)")
        report.resumeAll()
        cut.leafGate.open()
        _ = await report.restored.asyncMap { await $0.finalState() }
    }

    // MARK: - A failed end mark

    /// The error of the mark of the middle session in the tests of a failed end mark.
    private struct MarkFailed: Error {}

    /// Restores the chain with a runner whose end mark fails for the middle run, starts each
    /// run, and lets the leaf finish.
    ///
    /// - Parameter cut: The cut chain.
    /// - Returns: The restored caller and middle, started.
    /// - Throws: The error of `#require` when the restore gives no caller.
    private static func restoreWithFailedMiddleMark(_ cut: Cut) async throws
        -> (caller: AgentRun, middle: AgentRun)
    {
        try await restoreWithFailedMark(of: cut.middleID, cut)
    }

    /// Restores the chain with a runner whose end mark fails for the session `failing`, starts
    /// each run, and lets the leaf finish.
    ///
    /// - Parameters:
    ///   - failing: The session whose end mark fails.
    ///   - cut: The cut chain.
    ///   - callerMail: The host mail route of the runner, or `nil` (the default) for none.
    ///   - personNoticeSink: The sink of the notices for the person. The default drops each one.
    ///   - callRecording: The host's record of a completed call, or `nil` (the default) for none.
    /// - Returns: The restored caller and middle, started.
    /// - Throws: The error of `#require` when the restore gives no caller.
    private static func restoreWithFailedMark(
        of failing: ULID, _ cut: Cut, callerMail: AgentEnvironment.CallerMail? = nil,
        personNoticeSink: any PersonNoticeSink = DroppingPersonNoticeSink(),
        callRecording: AgentEnvironment.CallRecording? = nil
    ) async throws -> (caller: AgentRun, middle: AgentRun) {
        let directory = cut.directory
        let middleID = cut.middleID
        let runHarness = cut.harness.runHarness
        let environment = runHarness.environment(
            maxDepth: 4, callerMail: callerMail,
            sessionEnding: { session, reason in
                guard session != failing else { throw MarkFailed() }
                try await directory.markEnded(session, reason: reason)
            }, personNoticeSink: personNoticeSink)
        let runner = AgentRunner(
            registry: runHarness.registry,
            environment: environment.withRecordingRoot(cut.recordingRoot).withCallRecording(callRecording))
        let report = await runner.restoreInterrupted(of: cut.rootID, caller: nil, directory: directory)
        let callerRun = try #require(report.restored.first { $0.id == cut.callerID })
        let middleRun = try #require(report.restored.first { $0.id == middleID })
        report.resumeAll()
        cut.leafGate.open()
        return (callerRun, middleRun)
    }

    @Test("a restored child whose end mark fails gives its result, and the journal of its caller has the completed call")
    func aFailedMarkStillGivesTheResult() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }

        let restored = try await Self.restoreWithFailedMiddleMark(cut)
        let result = try await restored.caller.result()
        _ = try await restored.middle.result()
        let callerStatuses = try await cut.directory.runStatuses(of: cut.callerID)

        #expect(result.contains("e2e-middle"), "got: \(result)")
        #expect(callerStatuses.values.contains(.completed(.succeeded)), "\(callerStatuses)")
    }

    @Test("the caller of a restored child whose end mark fails gets the reason with the result")
    func aFailedMarkGivesTheReasonToTheCaller() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let reason = AgentRunEndError.notSaved(reason: String(describing: MarkFailed()))

        let restored = try await Self.restoreWithFailedMiddleMark(cut)
        let result = try await restored.caller.result()
        _ = await restored.middle.finalState()

        #expect(result.contains(reason.message), "got: \(result)")
        #expect(result.contains(String(describing: MarkFailed())), "the mark error itself is missing: \(result)")
    }

    @Test("a restored run whose caller is not live and whose end mark fails is recorded as completed, and a second restore does not run it")
    func anUnclaimedResultIsRecordedForTheNextRestore() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let directory = cut.directory

        let restored = try await Self.restoreWithFailedMark(
            of: cut.callerID, cut,
            callRecording: { caller, key, outcome, detail in
                try await directory.recordCompletedCall(key, of: caller, outcome: outcome, detail: detail)
            })
        _ = await restored.middle.finalState()
        _ = await restored.caller.finalState()
        let rootStatuses = try await directory.runStatuses(of: cut.rootID)
        let later = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, directory: directory)

        #expect(rootStatuses.values.contains(.completed(.succeeded)), "\(rootStatuses)")
        #expect(later.restored.isEmpty, "\(later.restored.map(\.id))")
    }

    /// The failures of the record of a completed call that give the person a notice: a failed
    /// write, and a refusal of the directory that does not prove an end of the call.
    static let failuresWithNotice: [any Error & Sendable] = [
        RecordFailed(), SessionDirectoryError.unknownSession(ULID())
    ]

    /// A failed write of the record of a completed call.
    struct RecordFailed: Error {}

    @Test(
        "a record of the completed call that fails gives the person one notice, and the result still goes as mail",
        arguments: 0..<failuresWithNotice.count)
    func aFailedRecordGivesANotice(failure: Int) async throws {
        let error = Self.failuresWithNotice[failure]
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let sink = RunPersonNoticeTests.RecordingSink()
        let mails = CallRecord<String>()

        let restored = try await Self.restoreWithFailedMark(
            of: cut.callerID, cut,
            callerMail: { message, _, _ in
                mails.add(message)
                return MailID()
            }, personNoticeSink: sink, callRecording: { _, _, _, _ in throw error })
        _ = await restored.middle.finalState()
        _ = await restored.caller.finalState()
        let notices = sink.notices.withLock { $0 }

        #expect(notices.map(\.kind) == [.notSaved], "\(notices)")
        #expect(
            notices.map(\.text)
                == ["The result of the agent “\(Self.caller)” couldn’t be saved. It may run again when the app starts."],
            "\(notices)")
        #expect(mails.all.count == 1, "\(mails.all)")
        #expect(mails.all.first != AgentsToolText.claimedResultWake, "\(mails.all)")
    }

    @Test("a record that the journal refuses because the call ended already gives no notice, and the result still goes as mail")
    func anEndedCallGivesNoNotice() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let sink = RunPersonNoticeTests.RecordingSink()
        let mails = CallRecord<String>()
        let ended = CompletedCallRecordError.alreadyEnded(
            session: cut.rootID, run: RunKey(tool: "agents", correlationID: "ended"), outcome: .failed)

        let restored = try await Self.restoreWithFailedMark(
            of: cut.callerID, cut,
            callerMail: { message, _, _ in
                mails.add(message)
                return MailID()
            }, personNoticeSink: sink, callRecording: { _, _, _, _ in throw ended })
        _ = await restored.middle.finalState()
        _ = await restored.caller.finalState()

        #expect(sink.notices.withLock { $0 }.isEmpty)
        #expect(mails.all.count == 1, "\(mails.all)")
    }

    @Test("a restored child whose end mark fails stays unended on disk, and a later restore finds it and ends it")
    func aFailedMarkLeavesTheRunForALaterRestore() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let restored = try await Self.restoreWithFailedMiddleMark(cut)
        _ = await restored.caller.finalState()
        _ = await restored.middle.finalState()
        let unended = try await Self.selected(under: cut.callerID, in: cut.directory).map(\.sessionID)

        let later = await Self.secondRunner(cut).restoreInterrupted(
            of: cut.callerID, caller: nil, directory: cut.directory)
        let marker = try await cut.directory.endMarker(of: cut.middleID)

        #expect(unended == [cut.middleID])
        #expect(later.restored.isEmpty, "\(later.restored.map(\.id))")
        #expect(marker?.reason == .finished, "\(String(describing: marker))")
    }

    // MARK: - The task prompt record

    @Test("a child of the host session that a kill cut before its first generate is restored with its task prompt")
    func taskPromptRestoresChildOfHostSession() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let source = Self.sourceWithoutRouterPrompt(of: cut.callerID, in: cut)

        let report = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, source: source)
        let callerRun = try #require(report.restored.first { $0.id == cut.callerID })

        #expect(report.failed.isEmpty, "\(report.failed)")
        #expect(try !Self.restoreChangedInstructions(of: callerRun))
        report.resumeAll()
        cut.leafGate.open()
        #expect(try await callerRun.result().contains("e2e-middle"))
    }

    @Test("a nested run that a kill cut before its first generate is restored with its task prompt")
    func taskPromptRestoresNestedRun() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let source = Self.sourceWithoutRouterPrompt(of: cut.leafID, in: cut)

        let report = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, source: source)
        let leafRun = try #require(report.restored.first { $0.id == cut.leafID })

        #expect(report.failed.isEmpty, "\(report.failed)")
        #expect(try !Self.restoreChangedInstructions(of: leafRun))
        report.resumeAll()
        cut.leafGate.open()
        let rootResult = try await report.restored[0].result()
        #expect(rootResult.contains("e2e-middle"), "got: \(rootResult)")
    }

    @Test("PAIR1-M the cut comes while the middle is in its first answer", arguments: [false, true])
    func pairOneMiddle(hidesLeafPrompt: Bool) async throws {
        let gate = ScriptedGate()
        let cut = try await Self.cutChain(continuing: true, firstMiddleGate: gate)
        defer {
            gate.open()
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let source = hidesLeafPrompt
            ? Self.sourceWithoutRouterPrompt(of: cut.leafID, in: cut)
            : RestoreSource(directory: cut.directory, recordingRoot: cut.recordingRoot)
        let report = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, source: source)
        #expect(report.failed.isEmpty, "\(report.failed)")
        report.resumeAll()
        cut.leafGate.open()
        let rootResult = try await report.restored[0].result()
        #expect(rootResult.contains("e2e-middle"), "got: \(rootResult)")
    }

    @Test("PAIR2-A the restored caller answers its resume prompt after the middle result")
    func pairTwoResultFirst() async throws {
        let gate = ScriptedGate()
        let cut = try await Self.cutChain(continuing: true, restoredCallerGate: gate)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let source = Self.sourceWithoutRouterPrompt(of: cut.leafID, in: cut)
        let report = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, source: source)
        report.resumeAll()
        cut.leafGate.open()
        _ = try await report.restored[1].result()
        gate.open()
        let rootResult = try await report.restored[0].result()
        #expect(rootResult.contains("e2e-middle"), "got: \(rootResult)")
    }

    @Test("PAIR2-B the restored caller answers its resume prompt before the middle starts")
    func pairTwoResumeFirst() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let source = Self.sourceWithoutRouterPrompt(of: cut.leafID, in: cut)
        let report = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, source: source)
        let callerRun = report.restored[0]
        report.resumeAll()
        try await NestedRunTests.waitUntil(callerRun) { run in
            !run.answers.isAnswerOpen && run.answers.lastReply.contains("The process stopped")
        }
        cut.leafGate.open()
        let rootResult = try await callerRun.result()
        #expect(rootResult.contains("e2e-middle"), "got: \(rootResult)")
    }

    @Test("PAIR3-A the restored middle answers its resume prompt after the leaf result")
    func pairThreeResultFirst() async throws {
        let gate = ScriptedGate()
        let cut = try await Self.cutChain(continuing: true, restoredMiddleGate: gate)
        defer {
            gate.open()
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let source = Self.sourceWithoutRouterPrompt(of: cut.leafID, in: cut)
        let report = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, source: source)
        #expect(report.failed.isEmpty, "\(report.failed)")
        let leafRun = try #require(report.restored.first { $0.id == cut.leafID })
        let middleRun = try #require(report.restored.first { $0.id == cut.middleID })
        report.resumeAll()
        cut.leafGate.open()
        _ = try await leafRun.result()
        // The leaf ended, and the restored middle still holds its answer to the resume prompt at
        // the gate: the middle cannot end before the gate opens.
        try #require(await gate.waitForArrival(orEndOf: middleRun))
        gate.open()
        let rootResult = try await report.restored[0].result()
        #expect(rootResult.contains("e2e-middle"), "got: \(rootResult)")
    }

    @Test("PAIR3-B the restored middle answers its resume prompt before the leaf result")
    func pairThreeResumeFirst() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let source = Self.sourceWithoutRouterPrompt(of: cut.leafID, in: cut)
        let report = await Self.secondRunner(cut).restoreInterrupted(of: cut.rootID, caller: nil, source: source)
        #expect(report.failed.isEmpty, "\(report.failed)")
        let middleRun = try #require(report.restored.first { $0.id == cut.middleID })
        report.resumeAll()
        try await NestedRunTests.waitUntil(middleRun) { run in
            !run.answers.isAnswerOpen && run.answers.lastReply.contains("The process stopped")
        }
        // The middle answered its resume prompt, and the leaf is still at its gate.
        #expect(middleRun.answers.lastReply.contains("The process stopped"), "got: \(middleRun.answers.lastReply)")
        cut.leafGate.open()
        let rootResult = try await report.restored[0].result()
        #expect(rootResult.contains("e2e-middle"), "got: \(rootResult)")
    }

    @Test("a task prompt record that cannot be read logs one warning, and the restore uses the next prompt source")
    func unreadableTaskPromptRecordIsLoggedAndSkipped() async throws {
        let (report, warnings) = try await TelemetryCapture.run(forbidding: []) { context in
            let cut = try await Self.cutChain(continuing: true, logger: context.logger)
            defer {
                try? cut.harness.delete()
                try? cut.layer.delete()
            }
            // A record that is not UTF-8 text cannot be read. The Router still holds the first
            // prompt of the caller.
            let record = cut.recordingRoot
                .appendingPathComponent(cut.callerID.description, isDirectory: true)
                .appendingPathComponent(AgentTaskPromptRecord.fileName, isDirectory: false)
            try Data([0xFF, 0xFE, 0xC3, 0x28]).write(to: record)

            let report = await Self.secondRunner(cut).restoreInterrupted(
                of: cut.rootID, caller: nil, directory: cut.directory)
            let warnings = context.logRecords.filter {
                "\($0.message)" == AgentsTelemetry.LogMessage.recordReadFailed && $0.level == .warning
            }
            let callerRun = try #require(report.restored.first { $0.id == cut.callerID })
            #expect(try !Self.restoreChangedInstructions(of: callerRun))
            report.resumeAll()
            cut.leafGate.open()
            _ = try await callerRun.result()
            return (report, warnings)
        }

        #expect(report.failed.isEmpty, "\(report.failed)")
        #expect(warnings.count == 1)
    }

    @Test("resumeAll starts the children before their callers")
    func resumeOrderIsLeavesUp() async throws {
        let cut = try await Self.cutChain(continuing: true)
        defer {
            try? cut.harness.delete()
            try? cut.layer.delete()
        }
        let report = await Self.secondRunner(cut).restoreInterrupted(
            of: cut.rootID, caller: nil, directory: cut.directory)

        #expect(report.resumeOrder.map(\.agent.id) == [Self.leaf, Self.middle, Self.caller])
        report.resumeAll()
        cut.leafGate.open()
        _ = try await report.restored[0].result()
    }
}

extension Sequence {
    /// Maps each element with an async closure, in order.
    func asyncMap<Value>(_ transform: (Element) async throws -> Value) async rethrows -> [Value] {
        var values: [Value] = []
        for element in self {
            values.append(try await transform(element))
        }
        return values
    }
}
