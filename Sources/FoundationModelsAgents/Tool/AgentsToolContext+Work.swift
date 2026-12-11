import Foundation
import FoundationModelsExtras
import FoundationModelsRouter
import ULID

/// The runs that one caller can see.
enum AgentRunVisibility: Equatable, Sendable {
    /// The runs of one caller: the runs whose ``AgentRun/caller`` is the
    /// session, or the host-driven runs for `nil`. Each call of the `agents`
    /// tool, and each endpoint call of a model, sees this set.
    case caller(ULID?)

    /// Each run. An endpoint call of a client of the host, or of the host,
    /// sees this set.
    case each

    /// Tells whether the caller can see `run`.
    ///
    /// - Parameter run: A run.
    /// - Returns: `true` when `run` is in the set.
    func sees(_ run: AgentRun) -> Bool {
        sees(caller: run.caller)
    }

    /// Tells whether the caller can see a run of the session `runCaller`.
    ///
    /// - Parameter runCaller: The session that started the run, or `nil` for a
    ///   host-driven run.
    /// - Returns: `true` when such a run is in the set.
    func sees(caller runCaller: ULID?) -> Bool {
        switch self {
        case .caller(let caller): runCaller == caller
        case .each: true
        }
    }
}

// The checks of the work verbs: `start agent`, `send agent`, `cancel agent`
// and `check agent`. The operations of the `agents` tool and the work fields of
// the `agents` endpoint (`startAgent`, `sendAgent`, `cancelAgent`, `agentRun`
// and `agentRuns`) call these functions, thus the two sides do the same
// checks.
extension AgentsToolContext {
    // MARK: - Start

    /// Starts the agent `name` with `prompt` for the session of
    /// `ToolContext.current`, after the checks of `start agent`.
    ///
    /// The call reads the catalog again, thus after a reload a changed agent
    /// runs with its new definition. The run gets the context of the call, the
    /// depth of this context plus one, and the slot that `model: inherit`
    /// selects here. The call never waits for the run.
    ///
    /// - Parameters:
    ///   - name: The id of the agent.
    ///   - prompt: The full task of the agent.
    ///   - workingDirectory: The folder of the run, or `nil` for the folder
    ///     of its creator (``requestedFolder(at:)``).
    /// - Returns: The run, also a run whose setup failed. A refusal for a
    ///   blank prompt, for a name that this context cannot start, for a depth
    ///   above the limit, for a folder that does not exist, or for a runner
    ///   that ``AgentRunner/stop()`` stopped.
    func startRun(name: String, prompt: String, workingDirectory: String?) async -> Result<AgentRun, AgentWorkRefusal> {
        if let refusal = Self.promptRefusal(prompt) {
            return .failure(refusal)
        }
        let startable = startableAgents()
        guard let definition = startable.first(where: { $0.id == name }) else {
            return .failure(unavailableRefusal(for: name, startable: startable.map(\.id)))
        }
        let maxDepth = runner.environment.maxDepth
        guard childDepth <= maxDepth else {
            return .failure(.invalid(AgentsToolText.atDepthLimit(maxDepth: maxDepth)))
        }
        let folder: URL?
        switch requestedFolder(at: workingDirectory) {
        case .success(let requested): folder = requested
        case .failure(let refusal): return .failure(refusal)
        }
        let started = await runner.startUnlessStopped(
            AgentRunRequest(
                definition: definition, prompt: prompt, context: ToolContext.current, inheritedSlot: inheritedSlot,
                depth: childDepth, parent: parent, agentsTool: AgentRun.agentsTool(of: runner),
                questionTarget: SubagentQuestionTarget.current, requestedDirectory: folder))
        guard let run = started else {
            return .failure(AgentWorkRefusal(kind: .runnerNotAvailable, texts: AgentsToolText.stopped))
        }
        return .success(run)
    }

    /// Gives the refusal of a prompt that holds no text.
    ///
    /// - Parameter prompt: The task of a run.
    /// - Returns: ``AgentsToolText/blankPrompt``, or `nil` when the prompt
    ///   holds text.
    static func promptRefusal(_ prompt: String) -> AgentWorkRefusal? {
        AgentDefinitionRules.holdsText(prompt) ? nil : .invalid(AgentsToolText.blankPrompt)
    }

    /// Gives the folder that the `workingDirectory` of a start names, when
    /// the folder exists (``requestedDirectory(at:)``).
    ///
    /// - Parameter path: The text of the field, or `nil` when the call has no
    ///   such field.
    /// - Returns: The absolute folder, or `nil` when the call names no folder.
    ///   A refusal for a folder that does not exist.
    func requestedFolder(at path: String?) -> Result<URL?, AgentWorkRefusal> {
        guard let folder = requestedDirectory(at: path) else {
            return .success(nil)
        }
        return Self.isFolder(folder) ? .success(folder) : .failure(.invalid(AgentsToolText.missingFolder(folder)))
    }

    /// Tells whether `url` is a folder that exists.
    ///
    /// The stack of Extras reads the file system: a one-layer stack whose
    /// root is `url` holds its root only when that root is a folder.
    ///
    /// - Parameter url: The folder that `workingDirectory` names.
    /// - Returns: `true` when the file system has a folder at `url`.
    private static func isFolder(_ url: URL) -> Bool {
        !DotfolderStack(layers: [DotfolderStack.Layer(source: .project, root: url)]).layerDirectories().isEmpty
    }

    /// Gives the refusal for a name that this context cannot start.
    ///
    /// - Parameters:
    ///   - name: The name of the agent.
    ///   - startable: The names of the agents that this context can start now.
    /// - Returns: The own-agent refusal when `name` is the agent of the run
    ///   that holds the tool. The disabled refusal when the agent is off. The
    ///   not-permitted refusal when the catalog has a model-visible agent
    ///   `name` that `Agent(a, b)` does not permit. Otherwise the
    ///   unknown-agent refusal, of the kind ``AgentWorkRefusal/Kind/notFound``.
    private func unavailableRefusal(for name: String, startable: [String]) -> AgentWorkRefusal {
        guard !isOwnAgent(name) else {
            return .invalid(AgentsToolText.ownAgent(name, available: startable))
        }
        if let texts = disabledTexts(forAgent: name, startable: startable) {
            return .invalid(texts)
        }
        let isVisible = runner.registry.catalog().definition(named: name)?.isModelVisible == true
        return isVisible
            ? .invalid(AgentsToolText.notPermitted(name, available: startable))
            : .notFound(AgentsToolText.unknownAgent(name, available: startable))
    }

    // MARK: - The runs of a caller

    /// Finds the run that `id` names, when the caller can see it.
    ///
    /// - Parameters:
    ///   - id: The id of a run, or the completion token of the `start agent`
    ///     call that started it (``run(named:)``).
    ///   - visibility: The runs that the caller can see.
    /// - Returns: The run, or `nil` when no run that the caller can see has
    ///   the id.
    func visibleRun(named id: String, to visibility: AgentRunVisibility) async -> AgentRun? {
        guard let run = await run(named: id), visibility.sees(run) else {
            return nil
        }
        return run
    }

    /// Gives each run of the runner that the caller can see: the runs in
    /// operation and the records of the finished runs.
    ///
    /// - Parameter visibility: The runs that the caller can see.
    /// - Returns: The runs, sorted by id.
    func visibleRuns(to visibility: AgentRunVisibility) async -> [AgentRun] {
        switch visibility {
        case .caller(let caller): await runner.runs(caller: caller)
        case .each: await runner.everyRun()
        }
    }

    // MARK: - Send

    /// Gives the refusal of a message that holds no text. This is the one
    /// blank-message check of `send agent` and `send caller`.
    ///
    /// - Parameter message: The text of the message.
    /// - Returns: ``AgentsToolText/blankMessage``, or `nil` when `message`
    ///   holds text.
    static func blankMessageRefusal(_ message: String) -> AgentWorkRefusal? {
        AgentDefinitionRules.holdsText(message) ? nil : .invalid(AgentsToolText.blankMessage)
    }

    /// Gives the refusal of `send agent` before the run is found: a blank
    /// message, or the id of the run that holds the tool
    /// (``isOwnRun(_:)``). A message to the caller goes through
    /// `send caller` only.
    ///
    /// - Parameters:
    ///   - message: The text of the message.
    ///   - id: The id of the run that gets the message.
    /// - Returns: The refusal, or `nil` when the send can go on.
    func sendRefusal(_ message: String, toRun id: String) -> AgentWorkRefusal? {
        if let refusal = Self.blankMessageRefusal(message) {
            return refusal
        }
        return isOwnRun(id) ? .invalid(AgentsToolText.ownRun(id)) : nil
    }

    /// Gives `message` to `run` (``AgentRun/deliver(_:from:)``), and records
    /// the message: one `agent.message.sent` log record and span event with
    /// the `to_run` direction (``record(_:)``).
    ///
    /// The sender is the session of the call (`MailSender.session(_:)` with
    /// the `sessionID` of `ToolContext.current`). A call that has no
    /// `ToolContext`, for example a call of the tool outside a Router session
    /// or a call of the endpoint from a client of the host, sends as
    /// `MailSender.user`.
    ///
    /// - Parameters:
    ///   - message: The text of the message.
    ///   - run: A run that the caller can see.
    /// - Returns: The run when it accepted the message, or the refusal for a
    ///   run that ended.
    /// - Throws: Never in practice: ``AgentRun/deliver(_:from:)`` throws only
    ///   for a sender that is not a session and not a user.
    func deliver(_ message: String, to run: AgentRun) throws -> Result<AgentRun, AgentWorkRefusal> {
        let sender: MailSender = ToolContext.current.map { .session($0.sessionID) } ?? .user
        let outcome = try run.deliver(message, from: sender)
        record(
            AgentMessageRecord(
                direction: .toRun, run: run, outcome: AgentsTelemetry.MessageOutcome(outcome), length: message.count))
        switch outcome {
        case .delivered(let mailID):
            AgentMessageSent.attach(
                mailID: mailID, direction: .toChild, receiverRunID: run.id, receiverSession: run.id,
                logger: runner.environment.makeRunLogger())
            return .success(run)
        case .ended(let state):
            return .failure(.invalid(AgentsToolText.runEnded(id: run.id.description, state: state)))
        }
    }
}
