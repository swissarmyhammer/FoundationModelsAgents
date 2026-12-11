import Foundation
import FoundationModelsExtras
import FoundationModelsRouter
import Synchronization
import Tracing
import ULID

/// One delegated task: one agent, one prompt, and one Router session.
///
/// `make` does the synchronous steps before it returns: it renders the
/// body, puts the instructions in order, makes the tools, matches the model,
/// and makes the session. Thus ``id`` is the session id at once. Only the
/// answers run in the background from `begin`, and nothing goes to the
/// caller while they run. The run ends when its session is idle, and the
/// reply of the last answer is the result. The run then closes its session,
/// and a finished run holds no session.
///
/// A run whose setup fails has no session. It gets a new ULID, no recording
/// directory, and the state ``AgentRunState/failed(_:)``.
///
/// A class, because the runner and the caller share one run. A `Mutex`
/// guards the state, thus the `Sendable` conformance is compiler-checked.
public final class AgentRun: Sendable {
    /// The state that the lock guards.
    private struct Storage {
        /// The state of the run.
        var state: AgentRunState

        /// The session of the run until its answers end, then `nil`.
        var session: (any RoutedSession)?

        /// The background task that drives the session, or `nil` for a run
        /// whose setup failed. It gives the final state of the run.
        var driver: Task<AgentRunState, Never>?

        /// The live progress of the run: its phase, its last tool calls, and
        /// the tail of its text.
        var progress = AgentRunProgress()

        /// The answers of the session so far.
        var answers = AgentRunAnswers()

        /// `true` from a `SessionEvent.workStarted` of the session to its
        /// next `SessionEvent.workEnded`: the no-work signal of the Router.
        var sessionHasWork = false

        /// The description of the hold of the mail while the Router holds the
        /// final messages of the children (`SessionEvent.mailDeliveryPaused`),
        /// or `nil` when no hold is in force. The start of a submission ends
        /// the hold: only user-type mail starts an answer while the Router
        /// holds the mail.
        var pause: String?

        /// `true` after a caller cancelled the run.
        var cancelReason = CancelReason.none

        /// Sends the snapshots of this run to the subscribers of the runner.
        var changeHub: RunChangeHub?

        /// The status that the hub got last, to send a snapshot for a change only.
        var publishedStatus: AgentRunSnapshot.Status?

        /// The start of a restored run that waits for ``AgentRun/resume()``.
        var heldBegin: (request: AgentRunRequest, environment: AgentEnvironment)?

        /// `true` after a stop of the runner (``AgentRun/cancelForShutdown()``),
        /// also for a run whose answers ended before the stop.
        var isRunnerStopped = false

        /// The wait of ``AgentRun/sendResult(_:)`` for the host call that sends
        /// the result to the caller, or `nil` when no such wait is open.
        var resultWait: CheckedContinuation<Void, Never>?

        /// Gives the value of an optional field and sets the field to `nil`.
        ///
        /// - Parameter field: The field.
        /// - Returns: The value that the field had.
        mutating func take<Value>(_ field: WritableKeyPath<Storage, Value?>) -> Value? {
            defer { self[keyPath: field] = nil }
            return self[keyPath: field]
        }

        /// The final state of the run from the time that its answers end, or
        /// `nil` before that time. ``state`` stays
        /// ``AgentRunState/running`` until the run cancels its children and
        /// closes its session. A cancel reads this value.
        var settled: AgentRunState?

        /// The count of messages from the caller that
        /// ``AgentRun/deliver(_:from:)`` accepted and did not yet put in the
        /// mail queue of the session. A held message (``callerMessages``) is
        /// in this count.
        var inboundMessages = 0

        /// The gate of the messages from the caller. It holds each message
        /// until the task prompt of the run is in the mail queue of the
        /// session.
        var callerMessages = CallerMessageGate.holding([])

        /// The count of all messages from the caller that
        /// ``AgentRun/deliver(_:from:)`` accepted. It only goes up. An idle
        /// check records it, and the run ends on that check only when the
        /// count did not change after it
        /// (``AgentRun/settle(idle:acceptedMessages:)``).
        var acceptedMessages = 0

        /// Each user-type mail that the run put in the mail queue of its
        /// session, in mail order: the task prompt first, then each message
        /// from the caller. The run adds a mail before it mails it, thus no
        /// answer can hold its id before the run knows it. An answer whose
        /// `mailIds` hold none of these ids is an answer to mail alone
        /// (``AgentRun/isAnswerToMailAlone(_:)``). The idle rule also reads
        /// these ids: the session is idle only when each of them has a
        /// terminal event.
        var mailedUserTypeMail: [Mail] = []

        /// The task that waits for the answer of each message from the
        /// caller that the run mailed (``AgentRun/awaitAnswer(ofCallerMessage:on:)``),
        /// or `nil` after the run ended. The run cancels each task when it
        /// ends (``AgentRun/end(in:)``).
        var callerAnswerWaits: [Task<Void, Never>]? = []

        /// The children of the run that called this run, or `nil`. Weak,
        /// because those children hold this run.
        weak var siblings: AgentRunChildren?

        /// The test hooks of the idle rule. They do nothing in a run that no
        /// test changes.
        var idleHooks = AgentRunIdleHooks()

        /// The last `check agent` text of the run in operation that each
        /// caller got, by the session id of the caller (``AgentRun/recordCheck(_:by:)``).
        var checkedTexts: [ULID?: String] = [:]
    }

    /// The gate of the messages from the caller of the run.
    ///
    /// The task prompt is the first mail of the session. `begin` starts the
    /// task that mails it, and returns before that task mails it. Thus a
    /// message from the caller that goes to the session before that time can
    /// come before the task prompt. The run holds each such message as a
    /// ``Mail``, and mails it at once after the task prompt is in the mail
    /// queue (``AgentRun/releaseHeldMessages(to:)``). After that time the
    /// mail queue is first in, first out, thus it keeps the order, and the
    /// gate is open. The hold is only for the time before the task prompt is
    /// in the queue.
    /// Why a cancel of the run was requested. One value holds the whole fact.
    private enum CancelReason {
        /// No cancel was requested.
        case none

        /// A stop of the runner asked for the cancel. The run does not mark
        /// its session as ended, thus the host can restore it.
        case shutdown

        /// A caller asked for the cancel. The run marks its session as ended.
        case caller
    }

    private enum CallerMessageGate {
        /// The run holds these mails, in the order that they arrived. The
        /// task prompt is not in the mail queue yet, or the run did not yet
        /// mail each held mail.
        case holding([Mail])

        /// The run mailed each held mail. A new message goes to the session
        /// at once.
        case open
    }

    /// What ``AgentRun/deliver(_:from:)`` does with one message from the
    /// caller.
    private enum MessageAdmission {
        /// Mail this mail to this session now.
        case send(Mail, any RoutedSession)

        /// The run holds the message, and sends it later. The value is the id of the mail.
        case held(MailID)

        /// The run does not accept the message: it started to end in this
        /// state.
        case ended(AgentRunState)
    }

    /// The id of the run. It is the session id and the name of the
    /// recording directory. A run whose setup failed has a new ULID.
    public let id: ULID

    /// The resolved agent. The run keeps it for its whole life.
    public let agent: AgentDefinition

    /// The session of the caller, or `nil` for a host-driven run.
    public let caller: ULID?

    /// The id of the run that started this run: the session of the caller
    /// when the caller is a run, or `nil` when the host or a session that is
    /// not a run started this run. The session of a run has the id of the
    /// run.
    let parentRunID: ULID?

    /// The depth of the run. A host-started run has depth one.
    public let depth: Int

    /// The directory of the recording of the session:
    /// `<recordingsDir>/<routerId>/<id>`. It is `nil` for a run whose setup
    /// failed.
    public let recordingDirectory: URL?

    /// The slot of the session, or `nil` for a run whose setup failed.
    let slot: ModelSlot?

    /// The context of the tool call that started the run, or `nil` for a
    /// host-driven run. It gives the lineage of the session.
    let context: ToolContext?

    /// The runs that this run started. The run finishes only after each of
    /// them ends and each mail of its call has a terminal event.
    let children: AgentRunChildren

    /// The completion token of the `start agent` call that started the run:
    /// the token of the live call, or for a restored run the token of the call
    /// in its first life. It is `nil` for a host-started run. The pending
    /// envelope of the call holds the token, and `check agent` and `cancel
    /// agent` accept it as the id of the run.
    public let completionToken: String?

    /// The working folder of the run, or `nil` when the setup of the run failed.
    public let workingDirectory: URL?

    /// Each session of the restore of this run that moved to another model or
    /// slot, because the recorded slot holds another model now. It is empty
    /// for a run that was not restored, and for a run that restored onto its
    /// recorded model. A host records one notice for each change.
    public let modelChanges: [RestoredSession.ModelChange]

    /// The run as the `agents` tool sees a parent, or `nil` when the setup failed. A
    /// restored child of this run adds itself to its family.
    let parentRun: ParentRun?

    /// The watch of the session of the run. The follower of the run feeds
    /// it, and the run waits on it before it closes its session.
    let sessionWatch = ParentSessionWatch()

    /// The count of the passes of the control loop over all the answers of
    /// the run, and the `maxTurns` limit of the agent.
    let turns: AgentRunTurns

    /// The one `WorkKind.childSession` lease of the call that started the
    /// run, in the registry of the session of that call. The drive of the
    /// run begins it, its follower changes it after each work event of the
    /// session, and the drive ends it.
    let childSessionWork: ChildSessionWork

    /// The signals that decide the end of the run.
    let signals = AgentRunSignals()

    /// The mutable state of the run.
    private let storage: Mutex<Storage>

    /// `true` when the setup of the run failed: the run made no session and
    /// ran no answer. Its state is ``AgentRunState/failed(_:)`` from the
    /// start.
    var isSetupFailure: Bool {
        slot == nil
    }

    /// The id of the session of the run. It is equal to ``id``, or `nil` for a
    /// run whose setup failed, because that run has no session. Use it, not
    /// ``id``, when you compare the run with a session id, for example the
    /// `sessionID` of a `ToolContext`.
    var sessionID: ULID? {
        isSetupFailure ? nil : id
    }

    /// The state of the run.
    public var state: AgentRunState {
        storage.withLock { $0.state }
    }

    /// The hold of the mail of a run in operation, or `nil` when the run is
    /// not paused.
    ///
    /// The Router holds the final messages of the runs that this run started
    /// when too many answers in a row came from mail alone
    /// (`SessionEvent.mailDeliveryPaused`). The run then starts no answer and
    /// no new run. It waits until each run that it started ends, then it ends
    /// as ``AgentRunFailure/mailDeliveryPaused(_:)`` with the held results. A
    /// message from the caller (``deliver(_:from:)``) ends the hold, and the
    /// run goes on. While the run waits, this value tells the hold and the
    /// count of runs that it waits for, thus a host can see that the run does
    /// not hang.
    public var pause: AgentRunPause? {
        let description = storage.withLock { storage in
            storage.state == .running ? storage.pause : nil
        }
        return description.map { AgentRunPause(description: $0, openChildren: children.openCount) }
    }

    /// The description of the hold of the mail, or `nil` when no hold is in
    /// force.
    var pauseDescription: String? {
        storage.withLock { $0.pause }
    }

    /// The session that the run holds: the session of the answers in
    /// operation, or `nil` after the answers end. The run never gives the
    /// session to the caller.
    var heldSession: (any RoutedSession)? {
        storage.withLock { $0.session }
    }

    /// The live progress of the run, with the pass count of ``turns``. A
    /// read takes only the locks of the run, thus it never waits for an
    /// answer.
    var progress: AgentRunProgress {
        var progress = storage.withLock { $0.progress }
        progress.passes = turns.count
        return progress
    }

    /// Keeps `text` as the last `check agent` text that `caller` got for the
    /// run in operation.
    ///
    /// - Parameters:
    ///   - text: The text of the run in operation for this check.
    ///   - caller: The session id of the caller, or `nil` for a call
    ///     outside a Router session.
    /// - Returns: `true` when the last check of `caller` gave the same text,
    ///   thus nothing changed after that check.
    func recordCheck(_ text: String, by caller: ULID?) -> Bool {
        storage.withLock { storage in
            let isUnchanged = storage.checkedTexts[caller] == text
            storage.checkedTexts[caller] = text
            return isUnchanged
        }
    }

    /// The part of the life of the run after its setup.
    var phase: AgentRunPhase {
        storage.withLock { $0.progress.phase }
    }

    /// The answers of the session of the run so far.
    var answers: AgentRunAnswers {
        storage.withLock { $0.answers }
    }

    /// `true` while the session of the run has work, as its last work event
    /// tells it: a `SessionEvent.workStarted` with no
    /// `SessionEvent.workEnded` after it. Queued mail, an answer that runs,
    /// an open tool call or background run, and a child session are work.
    var sessionHasWork: Bool {
        storage.withLock { $0.sessionHasWork }
    }

    /// `true` after a caller cancelled the run.
    var isCancelRequested: Bool {
        storage.withLock { $0.cancelReason != .none }
    }

    /// The test hooks of the idle rule of the run.
    var idleHooks: AgentRunIdleHooks {
        storage.withLock { $0.idleHooks }
    }

    /// Makes a run.
    ///
    /// - Parameters:
    ///   - id: The id of the run.
    ///   - request: The inputs of the run.
    ///   - made: The session and its slot, or `nil` when the setup failed.
    ///   - family: The children of the run.
    ///   - state: The first state of the run.
    ///   - modelChanges: The model changes of the restore of the run, or empty.
    private init(
        id: ULID, request: AgentRunRequest, made: AgentSessionMaker.Made?, family: ParentRun.Family,
        state: AgentRunState, modelChanges: [RestoredSession.ModelChange] = []
    ) {
        self.id = id
        self.agent = request.definition
        self.caller = request.context?.sessionID ?? request.restoredCaller
        self.parentRunID = request.parent == nil ? nil : (request.context?.sessionID ?? request.restoredCaller)
        self.depth = request.depth
        self.recordingDirectory = made?.session.recordingDirectory
        self.slot = made?.slot
        self.context = request.context
        self.children = family.children
        self.completionToken = request.context?.completionToken ?? request.restoredToken
        self.workingDirectory = made?.workingDirectory
        self.modelChanges = modelChanges
        self.parentRun = made.map { made in
            ParentRun(
                depth: request.depth, slot: made.slot, agentID: request.definition.id, family: family,
                workingDirectory: made.workingDirectory)
        }
        self.turns = AgentRunTurns(limit: request.definition.maxTurns)
        self.childSessionWork = ChildSessionWork(call: request.context, childSessionID: id)
        self.storage = Mutex(Storage(state: state, session: made?.session, driver: nil))
        let siblings = request.parent?.children
        storage.withLock { $0.siblings = siblings }
        let continuation = signals.continuation
        children.onChildEnd { continuation.yield(.childEnded) }
    }

    /// Gives the maker of the `agents` tool of each run that `runner` starts.
    ///
    /// A run uses the maker only when its `tools` key has an `Agent`,
    /// `Agent(a, b)`, or `agents` entry. The tool of a run is new for each
    /// run. `Agent(a, b)` limits it to the names `a` and `b`. The tool
    /// knows the run as its ``ParentRun``, thus each run that it starts has
    /// this run as its caller, the depth of this run plus one, and the slot
    /// of this run for `model: inherit`. The tool also keeps the link to the
    /// caller of this run, and gives the operations of its grant.
    ///
    /// - Parameter runner: The runner that owns each run that the tool
    ///   starts.
    /// - Returns: The maker.
    static func agentsTool(of runner: AgentRunner) -> AgentRunRequest.AgentsToolMaker {
        { parent, callerLink, grant, allowedNames in
            try await AgentsTool.make(
                context: AgentsToolContext(
                    runner: runner, allowedNames: allowedNames, parent: parent, callerLink: callerLink, grant: grant))
        }
    }

    /// Makes the run of `request`: the setup, and no answer.
    ///
    /// The setup is done when the call returns, thus the run has its id. The
    /// session gets no prompt until ``begin(_:environment:)``. Thus the runner
    /// can put the run in its index before the session can call a tool. A
    /// message from the caller before that time waits in the run
    /// (``deliver(_:from:)``).
    ///
    /// The call writes the task prompt beside the `index.md` of the new session
    /// (`AgentTaskPromptRecord`) before it returns, thus before the runner puts
    /// the run in its index and the host sees it. A restore after a kill in that
    /// interval then has the prompt.
    ///
    /// Each run has one span and its log records (``traced(in:_:)``), a child
    /// of the `ServiceContext` of the caller. The span and the records of a
    /// run whose setup failed start and end in this call.
    ///
    /// - Parameters:
    ///   - request: The inputs of the run.
    ///   - environment: The dependencies and the limits of the runs.
    ///   - renderer: Renders the body of the agent.
    /// - Returns: The run, in ``AgentRunState/running``, or in
    ///   ``AgentRunState/failed(_:)`` when the setup failed.
    internal static func make(
        _ request: AgentRunRequest, environment: AgentEnvironment, renderer: AgentBodyRenderer
    ) async -> AgentRun {
        let family = ParentRun.Family()
        let made: AgentSessionMaker.Made
        do {
            made = try await AgentSessionMaker(environment: environment, renderer: renderer)
                .makeSession(for: request, family: family)
        } catch {
            let run = AgentRun(id: ULID(), request: request, made: nil, family: family, state: .failed(error))
            _ = await run.traced(in: environment) { _ in run.state }
            return run
        }
        recordTaskPrompt(of: request, in: made.session, environment: environment)
        return AgentRun(id: made.session.id, request: request, made: made, family: family, state: .running)
    }

    /// Writes the task prompt of `request` beside the `index.md` of `session`. A write that
    /// fails does not stop the run: the call logs it
    /// (``Logging/Logger/logTaskPromptNotRecorded(agentName:runID:error:)``).
    ///
    /// - Parameters:
    ///   - request: The inputs of the run.
    ///   - session: The new session of the run.
    ///   - environment: The environment of the run. It gives the logger.
    private static func recordTaskPrompt(
        of request: AgentRunRequest, in session: any RoutedSession, environment: AgentEnvironment
    ) {
        do {
            try AgentTaskPromptRecord.write(request.prompt, inSessionFolder: session.recordingDirectory)
        } catch {
            environment.makeRunLogger().logTaskPromptNotRecorded(
                agentName: request.definition.id, runID: session.id, error: error)
        }
    }

    /// Makes the run of a recorded child: the same setup as ``make(_:environment:renderer:)``,
    /// but the session is the restored session of the child, with the tools
    /// and the instructions of the current definition and catalog.
    ///
    /// The session restores onto the model that is resident in its recorded
    /// slot now, also when that model is not the recorded model. The run
    /// then gives each change in ``modelChanges``.
    ///
    /// - Parameters:
    ///   - request: The inputs of the run. Its `restoredCaller` is the caller
    ///     session of the child.
    ///   - sessionID: The session id of the recorded child.
    ///   - environment: The dependencies and the limits of the runs.
    ///   - renderer: Renders the body of the agent.
    /// - Returns: The run, in ``AgentRunState/running``.
    /// - Throws: ``AgentRunRestoreError/setupFailed(_:)``;
    ///   ``AgentRunRestoreError/sessionInTrash`` when the Router refuses the restore because a
    ///   Move to Trash of the session runs now; ``AgentRunRestoreError/sessionRestoreInProgress``
    ///   when it refuses the restore because a different restore of the session runs now; or
    ///   ``AgentRunRestoreError/sessionRestoreFailed(_:)`` for each other error of the Router.
    internal static func restore(
        _ request: AgentRunRequest, sessionID: ULID, claiming claims: Set<RunKey>, environment: AgentEnvironment,
        renderer: AgentBodyRenderer
    ) async throws(AgentRunRestoreError) -> AgentRun {
        let family = ParentRun.Family()
        let maker = AgentSessionMaker(environment: environment, renderer: renderer)
        let setup: AgentSessionMaker.ResolvedSetup
        do {
            setup = try await maker.resolveSetup(for: request, family: family)
        } catch {
            throw .setupFailed(String(describing: error))
        }
        let restored: RestoredSession
        do {
            restored = try await ModelMatch.model(of: setup.slot, in: environment.profile).restoreSession(
                id: sessionID, recordingRoot: environment.recordingRoot, instructions: setup.instructions, tools: setup.tools,
                inlineSettleGrace: environment.inlineSettleGrace,
                correctiveRetryCap: environment.correctiveRetryCap, personNoticeSink: environment.personNoticeSink,
                userPresence: environment.runUserPresence, claimingRuns: claims,
                transcriptReader: environment.transcriptReader, acceptingResidentModel: true)
        } catch SessionDirectoryError.trashedSession(let id) where id == sessionID {
            throw .sessionInTrash
        } catch SessionDirectoryError.liveSession(let id) where id == sessionID {
            throw .sessionRestoreInProgress
        } catch {
            throw .sessionRestoreFailed(String(describing: error))
        }
        let made = AgentSessionMaker.Made(
            session: restored.session, slot: setup.slot, workingDirectory: setup.workingDirectory)
        return AgentRun(
            id: sessionID, request: request, made: made, family: family, state: .running,
            modelChanges: restored.modelChanges)
    }

    /// Begins the answers of a run that ``make(_:environment:renderer:)``
    /// gave. Call it one time for each run.
    ///
    /// A run whose caller is a run adds itself to the children of that run
    /// before its answers start. The answers then run in the background. A
    /// run whose setup failed has no session, thus the call does nothing.
    ///
    /// - Parameters:
    ///   - request: The inputs of the run: the request of `make`.
    ///   - environment: The dependencies and the limits of the runs.
    internal func begin(_ request: AgentRunRequest, environment: AgentEnvironment, adopt: Bool = true) {
        guard let session = heldSession else { return }
        let isAdopted = adopt ? (request.parent?.children.add(self) ?? true) : true
        startDriver(
            on: session, prompt: request.prompt, questionTarget: request.questionTarget, environment: environment,
            resultMail: request.resultMail)
        if !isAdopted {
            cancel()
        }
    }

    /// Waits for the run to end, and gives its result.
    ///
    /// A cancel of the task that waits cancels the run (``cancel()``). The
    /// call then throws `CancellationError` when the run ends as cancelled.
    /// A run that ended before the cancel gives its result as usual.
    ///
    /// - Returns: The reply of the last answer of the run.
    /// - Throws: The ``AgentRunFailure`` of a failed run, or
    ///   `CancellationError` for a cancelled run.
    public func result() async throws -> String {
        let final = await withTaskCancellationHandler {
            await finalState()
        } onCancel: {
            cancel()
        }
        switch final {
        case .finished(let text):
            return text
        case .failed(let failure):
            throw failure
        case .cancelled, .running:
            throw CancellationError()
        }
    }

    /// Waits for the run to end, and gives its final state. It does not throw
    /// for a failed or a cancelled run.
    ///
    /// - Returns: The final state of the run. The session is closed when the
    ///   call returns.
    func finalState() async -> AgentRunState {
        let driver = storage.withLock { $0.driver }
        return await driver?.value ?? state
    }

    /// Connects the run to the change hub of its runner and sends its first snapshot.
    ///
    /// - Parameter hub: The hub.
    func attach(_ hub: RunChangeHub) {
        storage.withLock { $0.changeHub = hub }
        publishChange()
    }

    /// Sends a snapshot of the run to the hub when its status changed since the last one.
    func publishChange() {
        let current = status
        let (hub, isStart) = storage.withLock { storage -> (RunChangeHub?, Bool) in
            guard storage.publishedStatus != current else { return (nil, false) }
            let isStart = storage.publishedStatus == nil
            storage.publishedStatus = current
            return (storage.changeHub, isStart)
        }
        hub?.publish(self, isStart: isStart)
    }

    /// Keeps the start of the run until ``resume()``. The run has its session
    /// and its place in the family of its caller, and it gets no message.
    ///
    /// - Parameters:
    ///   - request: The request that ``begin(_:environment:adopt:)`` gets.
    ///   - environment: The environment of the run.
    func holdStart(_ request: AgentRunRequest, environment: AgentEnvironment) {
        storage.withLock { $0.heldBegin = (request, environment) }
    }

    /// Starts a run that waits for its start (`holdStart(_:environment:)`).
    /// A host restores a caller and its children first, then resumes them, thus
    /// the caller does not end before its children are attached. The call does
    /// nothing for a run that started, and for a cancelled run.
    public func resume() {
        let held = storage.withLock { $0.take(\.heldBegin) }
        if let held {
            begin(held.request, environment: held.environment, adopt: false)
        }
    }

    /// Cancels the answers of the run and the runs that it started. The run
    /// stops its session, cancels its open children and waits for them, then
    /// closes its session and goes to ``AgentRunState/cancelled``. A run that
    /// ended stays as it is.
    ///
    /// The cancel is a signal to the task that drives the run, not a cancel
    /// of that task. Thus the task still reads the session events while it
    /// stops the session and waits for the children.
    public func cancel() {
        storage.withLock { $0.cancelReason = .caller }
        signals.continuation.yield(.cancelRequested)
        cancelHeldStart()
    }

    /// Cancels the run for a stop of the runner. The run then does not mark
    /// its session as ended (``markEnded(for:environment:)``), thus the host
    /// can restore it at its next start.
    func cancelForShutdown() {
        let resultWait = storage.withLock { storage in
            if storage.cancelReason == .none {
                storage.cancelReason = .shutdown
            }
            storage.isRunnerStopped = true
            return storage.take(\.resultWait)
        }
        resultWait?.resume()
        signals.continuation.yield(.cancelRequested)
        cancelHeldStart()
    }

    /// Ends a run that waits for ``resume()``: it starts no answer, closes its
    /// session, and goes to ``AgentRunState/cancelled``.
    private func cancelHeldStart() {
        let held = storage.withLock { $0.take(\.heldBegin) }
        guard let held, let session = heldSession else { return }
        let wasShutdown = isShutdownCancel
        let driver = Task {
            await session.close()
            await self.conclude(
                .cancelled, wasShutdown: wasShutdown, environment: held.environment,
                resultMail: held.request.resultMail)
            return AgentRunState.cancelled
        }
        storage.withLock { $0.driver = driver }
    }

    /// Ends a run: the mark first, then the result to the caller, then the final state.
    ///
    /// The result goes first, thus a caller that is a run does not end before it has the
    /// result. The caller can answer the result before this run has its final state, thus a
    /// run that sent its result as mail tells its caller after the final state
    /// (``AgentRunSignal/childEnded``).
    ///
    /// The mark is durable before the result goes anywhere. A run that a stop of the runner
    /// cancelled posts no mark and no result, thus a later start of the host restores it. A mark
    /// that the Router refuses for a suspended session posts no result of a restored run, for the
    /// same reason. A mark that fails, for example on a full disk, is logged, and the result goes
    /// to the caller all the same: a caller must not lose the result. The result then has the
    /// reason, ``AgentRunEndError/notSaved(reason:)``, after its text, and the run writes no mark,
    /// thus the session stays unended on disk and a later restore finds it. When the caller claimed
    /// the call, its journal has the completed call, and the next restore marks the run ended and
    /// does not restore it (``AgentRunner/restoreInterrupted(of:caller:directory:prompts:)``). For
    /// a caller that is not live, the runner records the completed call with
    /// ``AgentEnvironment/callRecording``, and a record that fails gives the person a notice
    /// (``AgentRunner/recordUnclaimedCall(of:agentName:outcome:detail:mark:)``).
    ///
    /// - Parameters:
    ///   - final: The final state of the answers.
    ///   - wasShutdown: `true` when a stop of the runner asked for the cancel before the answers
    ///     ended.
    ///   - environment: The environment of the run.
    ///   - resultMail: Sends the result of a restored run to its caller, or `nil`.
    private func conclude(
        _ final: AgentRunState, wasShutdown: Bool, environment: AgentEnvironment,
        resultMail: AgentRunRequest.ResultMail?
    ) async {
        let mark = await markEnded(for: final, wasShutdown: wasShutdown, environment: environment)
        if mark != .suspended, !wasShutdown, let resultMail {
            let report = callerReport(of: final, mark: mark)
            await sendResult { await resultMail(final, report, mark) }
        }
        guard resultMail != nil else {
            end(in: final)
            return
        }
        await idleHooks.afterResultMail()
        end(in: final)
        storage.withLock { $0.siblings }?.childDidEnd()
    }

    /// Sends the result of a restored run to its caller with `send`, and waits until `send`
    /// returns or the runner stops.
    ///
    /// `send` calls host closures (``AgentEnvironment/claimCompletion`` and
    /// ``AgentEnvironment/callerMail``). A host closure that does not return must not hold the
    /// run, and ``AgentRunner/stop()`` that waits for the run, for ever. Thus a stop of the runner
    /// ends the wait, also a stop that came before the send. `send` always starts, in its own
    /// task, and ends when the host closure returns.
    ///
    /// - Parameter send: Sends the result.
    private func sendResult(_ send: @escaping @Sendable () async -> Void) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let isRunnerStopped = storage.withLock { storage in
                if !storage.isRunnerStopped {
                    storage.resultWait = continuation
                }
                return storage.isRunnerStopped
            }
            Task {
                await send()
                self.storage.withLock { $0.take(\.resultWait) }?.resume()
            }
            if isRunnerStopped {
                continuation.resume()
            }
        }
    }

    /// Gives the text that a restored run sends to its caller at its end: the text of the final
    /// state, and after a failed mark also the `toolAnswer` of ``AgentRunEndError/notSaved(reason:)``
    /// after a blank line. Thus the caller gets the end and the reason, and the session stays
    /// unended on disk.
    ///
    /// - Parameters:
    ///   - final: The final state of the run.
    ///   - mark: The result of the mark of the end.
    /// - Returns: The text for the caller.
    private func callerReport(of final: AgentRunState, mark: SessionEndMark) -> String {
        let result = report(of: final)
        guard case .failed(let reason) = mark else { return result }
        return result + "\n\n" + AgentRunEndError.notSaved(reason: reason).toolAnswer
    }

    /// Marks the session of the run as ended, when the run reached a real
    /// end: it finished, it failed, or its caller cancelled it. The call
    /// comes before the result of the run is given. A run with no session,
    /// and a run that a stop of the runner cancelled, mark nothing. A mark
    /// that throws does not change the result of the run.
    ///
    /// - Parameters:
    ///   - final: The final state of the run.
    ///   - environment: The environment that holds the closure of the mark.
    /// - Returns: The result of the mark: `.marked` also when there is nothing to mark.
    private func markEnded(
        for final: AgentRunState, wasShutdown: Bool, environment: AgentEnvironment
    ) async -> SessionEndMark {
        guard environment.sessionEnding != nil, heldSession != nil, !wasShutdown else { return .marked }
        let reason: SessionEndReason
        switch final {
        case .finished:
            reason = .finished
        case .failed:
            reason = .failed
        case .cancelled:
            reason = .cancelled
        case .running:
            return .marked
        }
        return await environment.markSessionEnded(id, reason: reason, metadata: identityMetadata)
    }

    /// `true` when a stop of the runner asked for the cancel of the run.
    var isShutdownCancel: Bool {
        storage.withLock { $0.cancelReason == .shutdown }
    }

    /// Cancels the run, and tells what the cancel did (`cancel agent`).
    ///
    /// The final state of a run is known when its answers end, before it
    /// cancels its children and closes its session. A cancel from that time
    /// on changes nothing, thus it tells the known final state.
    ///
    /// - Returns: ``CancelOutcome/reported(_:)`` with `.cancelled` when the
    ///   final state was not known: the cancel is sent, and the run stops
    ///   when its answer unwinds. ``CancelOutcome/alreadySettled(_:)`` with
    ///   the final message of the known final state when the run had ended
    ///   before the cancel.
    func requestCancel() -> CancelOutcome {
        let known = storage.withLock { storage in
            storage.settled ?? (storage.state == .running ? nil : storage.state)
        }
        guard let known, let finalMessage = finalMessage(for: known) else {
            cancel()
            return .reported(.cancelled)
        }
        return .alreadySettled(finalMessage)
    }

    /// Sends a message from the caller to the session of the run, or tells
    /// that the run ended.
    ///
    /// The run accepts the message while it is in operation: in the turn of
    /// its task prompt, and while it waits for its children. The session
    /// then answers the message before the run ends, because a message that
    /// the run accepted keeps it from the idle end
    /// (`acceptedMessagesIfIdle(on:)`, `settle(idle:acceptedMessages:)`).
    ///
    /// The sender gives the kind of the mail:
    ///
    /// - `MailSender.session(_:)`: an agent message from that session. The
    ///   Router puts the line "[message from session <id>]" and a notice
    ///   before the content, and fences the content as untrusted input in the
    ///   prompt, thus the run adds no prefix of its own.
    /// - `MailSender.user`: a host that is not a session. The mail is a user
    ///   message with the prompt `AgentsToolText.callerMessage(_:)`,
    ///   because no Router line names a user.
    /// - Each other sender throws ``AgentRunMessageError/unsupportedSender(_:)``,
    ///   and the run mails nothing.
    ///
    /// The run makes the `Mail` when it accepts the message. The task
    /// prompt is always the first mail of the session. Before the task
    /// prompt is in the mail queue, the run holds the mail
    /// (`CallerMessageGate`). The run mails each held mail, in order, at
    /// once after it mails the task prompt (`releaseHeldMessages(to:)`).
    /// After that time the mail queue is first in, first out, thus it keeps
    /// the order. A held message keeps the run from the idle end as a
    /// message on its way to the queue does. A run that is cancelled before
    /// it mails the task prompt does not mail its held messages.
    ///
    /// - Parameters:
    ///   - message: The text of the caller.
    ///   - sender: The sender of the message: `.session(id)` for a session,
    ///     or `.user` for a host that is not a session.
    /// - Returns: ``AgentRunMessageOutcome/delivered(_:)`` when the run accepted
    ///   the message: the session got it, or the run holds it.
    ///   ``AgentRunMessageOutcome/ended(_:)`` with the final state when the
    ///   run started to end before the message: its answers ended, a caller
    ///   cancelled it, or its setup failed.
    /// - Throws: ``AgentRunMessageError/unsupportedSender(_:)`` for a sender
    ///   that is not `.session(_:)` and not `.user`.
    public func deliver(_ message: String, from sender: MailSender) throws -> AgentRunMessageOutcome {
        let body = try Self.body(of: message, from: sender)
        let admission = storage.withLock { storage in
            Self.admit(Mail(sender: sender, body: body), in: &storage)
        }
        switch admission {
        case .send(let mail, let session):
            send(mail, to: session)
            return .delivered(mail.id)
        case .held(let id):
            return .delivered(id)
        case .ended(let state):
            return .ended(state)
        }
    }

    /// Gives the body of the mail of one message from the caller.
    ///
    /// - Parameters:
    ///   - message: The text of the caller.
    ///   - sender: The sender of the message.
    /// - Returns: An agent message for a session, or a user message with the
    ///   caller prefix for a user.
    /// - Throws: ``AgentRunMessageError/unsupportedSender(_:)`` for each
    ///   other sender.
    private static func body(of message: String, from sender: MailSender) throws -> MailBody {
        switch sender {
        case .session(let id):
            return .agentMessage(from: id, content: message)
        case .user:
            return .userMessage(prompt: AgentsToolText.callerMessage(message), options: UserMessageOptions())
        case .run, .elicitation, .catalog:
            throw AgentRunMessageError.unsupportedSender(sender)
        }
    }

    /// Mails each mail that ``deliver(_:from:)`` held, in order, and then
    /// opens the gate (``CallerMessageGate/open``). The run calls it one
    /// time, at once after it mails the task prompt
    /// (``mailTaskPrompt(_:to:)``). This is the only call that opens the
    /// gate. Thus each held message goes to the session after the task
    /// prompt. A message that arrives while this call mails is held too, and
    /// this call mails it, thus the order of the messages stays.
    ///
    /// - Parameter session: The session of the run.
    func releaseHeldMessages(to session: any RoutedSession) {
        while let mail = storage.withLock({ Self.takeHeldMessage(from: &$0) }) {
            send(mail, to: session)
        }
    }

    /// Decides what ``deliver(_:from:)`` does with `mail`, under the lock of
    /// the run.
    ///
    /// - Parameters:
    ///   - mail: The mail of the message. The run made it when it accepted
    ///     the message, and a held mail stays the same mail.
    ///   - storage: The state of the run. An accepted message goes in the
    ///     counts, and a held message goes in the gate.
    /// - Returns: The admission of the message.
    private static func admit(_ mail: Mail, in storage: inout Storage) -> MessageAdmission {
        if let settled = storage.settled {
            return .ended(settled)
        }
        if storage.cancelReason != .none {
            return .ended(.cancelled)
        }
        guard let session = storage.session else {
            return .ended(storage.state)
        }
        storage.inboundMessages += 1
        storage.acceptedMessages += 1
        guard case .holding(let held) = storage.callerMessages else {
            return .send(mail, session)
        }
        storage.callerMessages = .holding(held + [mail])
        return .held(mail.id)
    }

    /// Takes the first held mail from the gate, under the lock of the run.
    /// When no mail is held, the gate opens.
    ///
    /// - Parameter storage: The state of the run.
    /// - Returns: The first held mail, or `nil` when the gate is open.
    private static func takeHeldMessage(from storage: inout Storage) -> Mail? {
        guard case .holding(let held) = storage.callerMessages else {
            return nil
        }
        guard let first = held.first else {
            storage.callerMessages = .open
            return nil
        }
        storage.callerMessages = .holding(Array(held.dropFirst()))
        return first
    }

    /// Puts one accepted message from the caller in the mail queue of the
    /// session, and removes it from the count of inbound messages. The
    /// session refuses the mail only after its close, when the run ends and
    /// does not answer it. When the mail is in the queue, the run waits for
    /// its answer (``awaitAnswer(ofCallerMessage:on:)``).
    ///
    /// - Parameters:
    ///   - mail: The mail of the message.
    ///   - session: The session of the run.
    private func send(_ mail: Mail, to session: any RoutedSession) {
        if mailUserTypeMail(mail, to: session) == nil {
            awaitAnswer(ofCallerMessage: mail.id, on: session)
        }
        storage.withLock { $0.inboundMessages -= 1 }
    }

    /// Starts one task that waits for the answer of the message from the
    /// caller with the id `id`. When the answer fails, the task gives the
    /// signal ``AgentRunSignal/callerAnswerFailed(_:)`` with the error of
    /// the answer. The answer of a message from the caller is not an answer
    /// to mail alone, thus no other signal tells its failure.
    ///
    /// The task is detached. Thus it does not take the task-local values of
    /// the tool call that sent the message, and the Router does not see the
    /// wait as a wait in the submission of that call. The run keeps the task
    /// (`Storage.callerAnswerWaits`), and cancels it when the run ends
    /// (``end(in:)``). A task that starts after the end of the run is
    /// cancelled at once. The run ends after it closed its session, thus the
    /// cancel does not cancel the queued mail.
    ///
    /// - Parameters:
    ///   - id: The id that `mail(_:)` of the session gave for the message.
    ///   - session: The session of the run.
    private func awaitAnswer(ofCallerMessage id: MailID, on session: any RoutedSession) {
        let continuation = signals.continuation
        let wait = Task.detached {
            do {
                _ = try await session.awaitAnswer(of: id)
            } catch {
                continuation.yield(.callerAnswerFailed(error))
            }
        }
        let isEnded = storage.withLock { storage in
            storage.callerAnswerWaits?.append(wait) == nil
        }
        if isEnded {
            wait.cancel()
        }
    }

    /// Mails one user-type mail of the run: the task prompt or a message from
    /// the caller. The run records the mail before it mails it
    /// (``mailedUserTypeMail``), thus no answer holds its id before the run
    /// knows it. The run does not keep the subscription of the mail: it
    /// reads the events of the mail from its session-event subscription.
    /// When the session refuses the mail, the run removes the record again.
    ///
    /// - Parameters:
    ///   - mail: The mail.
    ///   - session: The session of the run.
    /// - Returns: The refusal of the session, or `nil` when the mail is in
    ///   the queue.
    func mailUserTypeMail(_ mail: Mail, to session: any RoutedSession) -> (any Error)? {
        storage.withLock { $0.mailedUserTypeMail.append(mail) }
        do {
            _ = try session.mail(mail)
            return nil
        } catch {
            storage.withLock { $0.mailedUserTypeMail.removeAll { $0.id == mail.id } }
            return error
        }
    }

    /// Each user-type mail that the run put in the mail queue of its
    /// session, in mail order: the task prompt first, then each message from
    /// the caller. The idle rule reads the ids
    /// (``acceptedMessagesIfIdle(on:)``).
    var mailedUserTypeMail: [Mail] {
        storage.withLock { $0.mailedUserTypeMail }
    }

    /// Tells if an answer with the mail ids `mailIds` is an answer to mail
    /// alone: its ids hold none of the user-type mail that the run mailed
    /// (``mailedUserTypeMail``).
    ///
    /// - Parameter mailIds: The `mailIds` of an answer or of a failed answer.
    /// - Returns: `true` when no id is the id of the task prompt or of a
    ///   message from the caller.
    func isAnswerToMailAlone(_ mailIds: [MailID]) -> Bool {
        storage.withLock { storage in
            let userTypeIDs = Set(storage.mailedUserTypeMail.map(\.id))
            return !mailIds.contains(where: userTypeIDs.contains)
        }
    }

    /// Sets the test hooks of the idle rule of the run. Call it before
    /// ``begin(_:environment:)``.
    ///
    /// - Parameter hooks: The hooks.
    func install(_ hooks: AgentRunIdleHooks) {
        storage.withLock { $0.idleHooks = hooks }
    }

    /// Starts the background task that holds the span and the log records of
    /// the run (``traced(in:_:)``), and in it the task that drives the session
    /// of the run (``drive(_:prompt:questionTarget:observer:)``).
    ///
    /// The task of the span is not detached: it takes the task-local values
    /// of the caller. Thus the span is a child of the `ServiceContext` of the
    /// caller, and the log records go to the log capture of the caller when
    /// the environment gives no logger.
    /// The task that drives the session is detached, thus it does not take
    /// the `ToolContext` of the tool call that started the run. The tools of
    /// the session bind their own contexts. That task binds the context of
    /// the span, thus the session gets it when the run sends its task prompt,
    /// and the Router opens the submission spans of that prompt as children
    /// of the span of the run.
    ///
    /// - Parameters:
    ///   - session: The session of the run.
    ///   - prompt: The task prompt.
    ///   - questionTarget: The run of the session that started this run,
    ///     where the run sends the questions of its session, or `nil`. Only
    ///     the drive holds it, thus the run lets go of it when the drive ends.
    ///   - environment: The environment of the run. It gives the tracer of
    ///     the span and the logger of the records.
    private func startDriver(
        on session: any RoutedSession, prompt: String, questionTarget: SubagentQuestionTarget?,
        environment: AgentEnvironment, resultMail: AgentRunRequest.ResultMail? = nil
    ) {
        let driver = Task {
            await self.traced(in: environment) { spanContext in
                let answered = await Task.detached {
                    await ServiceContext.withValue(spanContext) {
                        await self.drive(
                            session, prompt: prompt, questionTarget: questionTarget,
                            observer: environment.runEventObserver)
                    }
                }.value
                // The cancel reason is read now, when the answers ended: a run that finished
                // before a stop of the runner is a real finish.
                let wasShutdown = self.isShutdownCancel
                let final = answered
                await self.conclude(
                    final, wasShutdown: wasShutdown, environment: environment, resultMail: resultMail)
                return final
            }
        }
        storage.withLock { $0.driver = driver }
    }

    /// Adds one event of the session to the record of the run: its progress,
    /// its answers, its phase, the hold of its mail, and its work state
    /// (``sessionHasWork``).
    ///
    /// `mailDeliveryPaused` starts a hold. The start of a submission ends it:
    /// while the Router holds the mail, only user-type mail starts an answer,
    /// for example a message from the caller.
    ///
    /// - Parameter event: An event of the session-event subscription.
    func record(_ event: SessionEvent) {
        storage.withLock { storage in
            storage.progress.apply(event)
            storage.answers.apply(event)
            storage.progress.phase = AgentRunPhase(after: storage.answers, current: storage.progress.phase)
            if case .mailDeliveryPaused(let hold) = event {
                storage.pause = hold.description
            }
            if case .submissionStarted = event {
                storage.pause = nil
            }
            if case .workStarted = event {
                storage.sessionHasWork = true
            }
            if case .workEnded = event {
                storage.sessionHasWork = false
            }
        }
        publishChange()
    }

    /// Records the final state of the run when its answers end. From this
    /// time on, ``requestCancel()`` tells this state.
    ///
    /// - Parameter final: The final state that the answers gave.
    /// - Returns: `final`.
    func settle(_ final: AgentRunState) -> AgentRunState {
        storage.withLock { $0.settled = final }
        return final
    }

    /// `true` after the run recorded its final state (``settle(_:)`` or
    /// ``settle(idle:acceptedMessages:)``). The run then makes no more idle
    /// checks.
    var isSettled: Bool {
        storage.withLock { $0.settled != nil }
    }

    /// The count of messages that ``deliver(_:from:)`` accepted, for the start of
    /// an idle check, or `nil` while a message is held or on its way to the
    /// mail queue of the session. The session is not idle then.
    var acceptedMessagesWhenNoneInbound: Int? {
        storage.withLock { storage in
            storage.inboundMessages == 0 ? storage.acceptedMessages : nil
        }
    }

    /// Records the final state of an idle run, when no message from the
    /// caller arrived after the idle check. One lock holds the check and the
    /// record, thus ``deliver(_:from:)`` accepts each message before this
    /// call, and the run then answers it, or refuses it after this call.
    ///
    /// - Parameters:
    ///   - final: The final state that the idle signal gave.
    ///   - acceptedMessages: The count of accepted messages that the idle
    ///     check read.
    /// - Returns: `final`, or `nil` when ``deliver(_:from:)`` accepted a message
    ///   after the idle check. The run then waits for its answer.
    func settle(idle final: AgentRunState, acceptedMessages: Int) -> AgentRunState? {
        storage.withLock { storage in
            guard storage.inboundMessages == 0, storage.acceptedMessages == acceptedMessages else {
                return nil
            }
            storage.settled = final
            return final
        }
    }

    /// Records the final state, lets go of the session, and cancels each
    /// task that waits for the answer of a message from the caller
    /// (``awaitAnswer(ofCallerMessage:on:)``). The run calls it after it
    /// closed its session. A task that starts later is cancelled at once.
    ///
    /// - Parameter final: The final state of the run.
    private func end(in final: AgentRunState) {
        let waits = storage.withLock { storage in
            storage.state = final
            storage.session = nil
            return storage.take(\.callerAnswerWaits) ?? []
        }
        for wait in waits {
            wait.cancel()
        }
        publishChange()
    }
}

/// Why ``AgentRun/deliver(_:from:)`` refused a message.
public enum AgentRunMessageError: Error, Sendable, Equatable {
    /// The sender cannot send a message to a run. Only a session
    /// (`MailSender.session(_:)`) and a host that is not a session
    /// (`MailSender.user`) can send one. The run mailed nothing.
    case unsupportedSender(MailSender)
}
