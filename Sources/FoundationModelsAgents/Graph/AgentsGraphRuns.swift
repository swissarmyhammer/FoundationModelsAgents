import FoundationModelsExtras
import Graphiti
import ULID

// The runs of the `agents` endpoint: the work mutations `startAgent`,
// `sendAgent` and `cancelAgent`, and the reads `agentRun` and `agentRuns`.
// They do the work of `start agent`, `send agent`, `cancel agent` and
// `check agent` of the `agents` tool, with the checks of the tool
// (`AgentsToolContext+Work.swift`). A read never changes the memory of the
// last check of the tool (`AgentRun.checkReport(by:)`).
//
// The caller of a call: when `ToolContext.current` has a session, a model
// calls through its GraphQL tool. Its run then has that session as its
// caller, as in the tool, and it sees only the runs of that session. Else a
// client of the host or the host calls: its run is a host-driven run with no
// caller, and it sees each run of each runner.

// MARK: - Types

/// The state of a run, as the `agents` endpoint names it.
enum AgentsGraphRunState: String, Codable, CaseIterable, Sendable {
    /// The run works.
    case running = "RUNNING"

    /// The run finished, and has its result.
    case finished = "FINISHED"

    /// The run failed.
    case failed = "FAILED"

    /// A caller cancelled the run.
    case cancelled = "CANCELLED"

    /// Gives the GraphQL name of the state of a run.
    ///
    /// - Parameter state: The state of the run.
    init(_ state: AgentRunState) {
        switch state {
        case .running: self = .running
        case .finished: self = .finished
        case .failed: self = .failed
        case .cancelled: self = .cancelled
        }
    }
}

/// The `AgentRun` object: one run of an agent, at the time of the call.
struct AgentsGraphRun: Sendable {
    /// The id of the run: the id of its session.
    let id: ToolkitID

    /// The id of the agent of the run.
    let agentId: ToolkitID

    /// The agent of the run in the catalog, or `nil` when the catalog has no
    /// such agent now.
    let agent: AgentsGraphAgent?

    /// The session that started the run, or `nil` for a host-driven run.
    let caller: ToolkitID?

    /// The run that started the run, or `nil`.
    let parentRunId: ToolkitID?

    /// The depth of the run. A host-driven run has depth one.
    let depth: Int

    /// The state of the run.
    let state: AgentsGraphRunState

    /// The time of the start of the run: the time of its id.
    let startedAt: DateTime

    /// The final text of a finished run, or `nil`.
    let result: String?

    /// The reason of a failed run, or `nil`.
    let failure: String?

    /// The progress of a run that works, or `nil` after its end.
    let progress: String?

    /// The working folder of the run, or `nil` when its setup failed.
    let workingDirectory: String?

    /// The text of the state of the run, as `check agent` gives it the first
    /// time.
    let report: String

    /// Makes the object of a run. The state of the run is read one time.
    ///
    /// - Parameters:
    ///   - run: The run.
    ///   - catalog: The catalog of the call, or `nil` before the first load.
    init(_ run: AgentRun, in catalog: AgentCatalog?) {
        let runState = run.state
        id = ToolkitID(run.id.description)
        agentId = ToolkitID(run.agent.id)
        agent = catalog.flatMap { catalog in
            catalog.definition(named: run.agent.id).map { AgentsGraphAgent($0, in: catalog) }
        }
        caller = run.caller.map { ToolkitID($0.description) }
        parentRunId = run.parentRunID.map { ToolkitID($0.description) }
        depth = run.depth
        state = AgentsGraphRunState(runState)
        startedAt = DateTime(run.id.timestamp)
        (result, failure) = Self.outcome(of: runState)
        progress = runState == .running ? run.progress.text : nil
        workingDirectory = run.workingDirectory?.path
        report = run.report(of: runState)
    }

    /// Gives the result and the failure of a state.
    ///
    /// - Parameter state: The state of a run.
    /// - Returns: The final text of a finished run, and the reason of a
    ///   failed run.
    private static func outcome(of state: AgentRunState) -> (result: String?, failure: String?) {
        switch state {
        case .finished(let text): (text, nil)
        case .failed(let failure): (nil, failure.reason)
        case .running, .cancelled: (nil, nil)
        }
    }
}

/// The `input` object of `startAgent`. Each field has the name of the
/// parameter of `start agent`.
struct StartAgentInput: Codable, Sendable {
    /// The id of the agent to start.
    let name: ToolkitID

    /// The full task for the agent.
    let prompt: String

    /// The working folder of the run, or `nil` for the folder of its creator.
    let workingDirectory: String?
}

/// The `input` object of `sendAgent`. Each field has the name of the
/// parameter of `send agent`.
struct SendAgentInput: Codable, Sendable {
    /// The id of the run that gets the message.
    let id: ToolkitID

    /// The text of the message.
    let message: String
}

/// The `input` object of `cancelAgent`. Its field has the name of the
/// parameter of `cancel agent`.
struct CancelAgentInput: Codable, Sendable {
    /// The id of the run to cancel.
    let id: ToolkitID
}

/// The arguments of `Query.agentRun`.
struct AgentsGraphRunArguments: Codable, Sendable {
    /// The id of the run, or the completion token of the `start agent` call
    /// that started it.
    let id: ToolkitID
}

/// The arguments of `Query.agentRuns`: the page.
struct AgentsGraphRunsArguments: Codable, Sendable {
    /// The most runs of the page, or `nil` for `ListPaging.defaultSize`.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?
}

// MARK: - Resolvers

extension AgentsGraphResolver {
    /// The name of the list of the runs in a cursor.
    private static let runsList = "agentRuns"

    /// The part of the list of the runs of each caller in a cursor.
    private static let eachCallerPart = "each"

    /// The order of the list of the runs: the order of their ids, which is
    /// the order of their starts.
    private static let runOrder = PageOrder<AgentRun> { run in .text(run.id.description) }

    /// Resolves `Mutation.startAgent`: starts a run, and never waits for it.
    ///
    /// The first runner of the registry starts the run. A model call starts
    /// it with the checks of `start agent`. A call of a client of the host or
    /// of the host starts a host-driven run with
    /// ``AgentRunner/start(_:prompt:workingDirectory:)``. A run whose setup
    /// failed is a `FAILED` run, not an error.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The agent, the prompt and the folder.
    /// - Returns: The run.
    /// - Throws: `CATALOG_NOT_LOADED`, `RUNNER_NOT_AVAILABLE`, `NOT_FOUND`
    ///   for an unknown agent, or `INVALID_AGENT`.
    func startAgent(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<StartAgentInput>
    ) async throws -> AgentsGraphRun {
        try context.requireWriteAccess()
        let input = arguments.input
        guard let runner = runners.first else {
            throw AgentsGraphError.runnerNotAvailable
        }
        guard let session = ToolContext.current?.sessionID else {
            return AgentsGraphRun(try await Self.startHostRun(input, on: runner), in: context.catalogOfRuns)
        }
        let started = await runner.endpointContext(ofSession: session).startRun(
            name: input.name.text, prompt: input.prompt, workingDirectory: input.workingDirectory)
        let run = try started.get()
        return AgentsGraphRun(run, in: context.catalogOfRuns)
    }

    /// Resolves `Mutation.sendAgent`: gives a message to a run, with the
    /// checks of `send agent`.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The run and the message.
    /// - Returns: The run that accepted the message.
    /// - Throws: `CATALOG_NOT_LOADED`, `RUNNER_NOT_AVAILABLE`, `NOT_FOUND`
    ///   for a run that the caller cannot see, or `INVALID_AGENT` for a blank
    ///   message, the run of the caller itself, or a run that ended.
    func sendAgent(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<SendAgentInput>
    ) async throws -> AgentsGraphRun {
        try context.requireWriteAccess()
        let input = arguments.input
        let toolContexts = try await runnerContexts()
        if let refusal = toolContexts.lazy.compactMap({ $0.sendRefusal(input.message, toRun: input.id.text) }).first {
            throw refusal
        }
        let (run, toolContext) = try await visibleRun(input.id, in: toolContexts)
        let delivered = try toolContext.deliver(input.message, to: run)
        return AgentsGraphRun(try delivered.get(), in: context.catalogOfRuns)
    }

    /// Resolves `Mutation.cancelAgent`: cancels a run and the runs that it
    /// started, as `cancel agent` does. A run that ended stays as it is.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The run.
    /// - Returns: The run.
    /// - Throws: `CATALOG_NOT_LOADED`, `RUNNER_NOT_AVAILABLE`, or `NOT_FOUND`
    ///   for a run that the caller cannot see.
    func cancelAgent(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<CancelAgentInput>
    ) async throws -> AgentsGraphRun {
        try context.requireWriteAccess()
        let (run, _) = try await visibleRun(arguments.input.id, in: try await runnerContexts())
        _ = run.requestCancel()
        return AgentsGraphRun(run, in: context.catalogOfRuns)
    }

    /// Resolves `Query.agentRun`: the state of one run, as `check agent`
    /// with an id gives it. The read does not change the memory of the last
    /// check of the tool.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The id of the run, or the completion token of its
    ///     `start agent` call.
    /// - Returns: The run, or `nil` when no run that the caller can see has
    ///   the id.
    func agentRun(context: AgentsGraphContext, arguments: AgentsGraphRunArguments) async -> AgentsGraphRun? {
        let toolContexts = await toolContexts()
        let found = try? await visibleRun(arguments.id, in: toolContexts)
        return found.map { AgentsGraphRun($0.run, in: context.catalogOfRuns) }
    }

    /// Resolves `Query.agentRuns`: one page of the runs that the caller can
    /// see, oldest first, as `check agent` with no id gives them.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The size and the cursor of the page.
    /// - Returns: The page.
    /// - Throws: `PageError` for a `first` below one or an `after` that is
    ///   not a cursor of the list.
    func agentRuns(
        context: AgentsGraphContext, arguments: AgentsGraphRunsArguments
    ) async throws -> AgentsGraphPage<AgentsGraphRun> {
        let request = try PageRequest(size: arguments.first, cursor: arguments.after)
        let visibility = Self.visibility
        var runs: [AgentRun] = []
        for toolContext in await toolContexts() {
            runs += await toolContext.visibleRuns(to: visibility)
        }
        let list = PageList(Self.runsList, parts: [Self.listPart(of: visibility)])
        let page = try ListPaging.page(
            of: runs.sorted { $0.id < $1.id }, id: \.id.description, order: Self.runOrder, request: request,
            list: list)
        return AgentsGraphPage(page) { run in AgentsGraphRun(run, in: context.catalogOfRuns) }
    }

    // MARK: - The feed of the runs

    /// Resolves `Query.runCursor`: the cursor of the newest change of the
    /// runs, to resume `runChanges(after:)` after it.
    ///
    /// - Returns: The cursor.
    func runCursor(context _: AgentsGraphContext, arguments _: NoArguments) async -> String {
        await directory.runChanges.changeLog.cursor
    }

    /// Resolves the source stream of `Subscription.runChanges`: one change
    /// for each start of a run, each change of its status, and its end, in
    /// the shared form of the changes.
    ///
    /// The caller sees the changes of the runs that it can see in
    /// `agentRuns`: a model, through its GraphQL tool, only the runs of its
    /// session; a client of the host, or the host, each run.
    ///
    /// - Parameter arguments: The cursor to resume after.
    /// - Returns: The visible changes after the cursor, or only the changes
    ///   after the start of the subscription when there is no cursor. The
    ///   stream ends with `RESYNC_REQUIRED` when the log cannot resume after
    ///   the cursor.
    func runChanges(
        context _: AgentsGraphContext, arguments: AgentsGraphChangesArguments
    ) async -> ChangeLog<RunChange>.Changes {
        let visibility = Self.visibility
        return await directory.runChanges.changeLog.changes(after: arguments.after) { change in
            visibility.sees(caller: change.caller)
        }
    }

    // MARK: - Support

    /// Each runner of the registry that the host still holds, oldest first.
    /// This is the one read of the directory of the runners for the run
    /// fields.
    private var runners: [AgentRunner] {
        directory.runners
    }

    /// The runs that the caller of the current call can see: the runs of its
    /// session for a model call, else each run.
    private static var visibility: AgentRunVisibility {
        ToolContext.current.map { .caller($0.sessionID) } ?? .each
    }

    /// Gives the part of the list of the runs for a cursor.
    ///
    /// - Parameter visibility: The runs that the caller can see.
    /// - Returns: The id of the session, or ``eachCallerPart``.
    private static func listPart(of visibility: AgentRunVisibility) -> String {
        switch visibility {
        case .caller(let caller): caller?.description ?? eachCallerPart
        case .each: eachCallerPart
        }
    }

    /// Gives the context of the endpoint of each runner of the registry, for
    /// the session of the current call.
    ///
    /// - Returns: One context for each runner, in the order of the runners.
    private func toolContexts() async -> [AgentsToolContext] {
        let session = ToolContext.current?.sessionID
        var contexts: [AgentsToolContext] = []
        for runner in runners {
            contexts.append(await runner.endpointContext(ofSession: session))
        }
        return contexts
    }

    /// Gives the context of each runner, when the registry has a runner.
    ///
    /// - Returns: One context for each runner.
    /// - Throws: ``AgentsGraphError/runnerNotAvailable`` when no runner is
    ///   left.
    private func runnerContexts() async throws -> [AgentsToolContext] {
        let contexts = await toolContexts()
        guard !contexts.isEmpty else {
            throw AgentsGraphError.runnerNotAvailable
        }
        return contexts
    }

    /// Finds the run that an id names, in each runner, when the caller can
    /// see it.
    ///
    /// - Parameters:
    ///   - id: The id of the run, or the completion token of its start.
    ///   - toolContexts: The context of each runner.
    /// - Returns: The run, and the context of its runner.
    /// - Throws: `NOT_FOUND` when no run that the caller can see has the id:
    ///   the refusal of the tool (``AgentsToolContext/unknownRunRefusal(_:ids:)``).
    private func visibleRun(
        _ id: ToolkitID, in toolContexts: [AgentsToolContext]
    ) async throws -> (run: AgentRun, context: AgentsToolContext) {
        let visibility = Self.visibility
        for toolContext in toolContexts {
            if let run = await toolContext.visibleRun(named: id.text, to: visibility) {
                return (run, toolContext)
            }
        }
        var ids: [String] = []
        for toolContext in toolContexts {
            ids += await toolContext.visibleRuns(to: visibility).map(\.id.description)
        }
        throw await AgentsToolContext.unknownRunRefusal(id.text, ids: ids.sorted())
    }

    /// Starts a host-driven run, with no caller, on a runner.
    ///
    /// The prompt and the folder have the checks of `start agent`. A relative
    /// folder starts from ``AgentEnvironment/workingDirectory``.
    ///
    /// - Parameters:
    ///   - input: The agent, the prompt and the folder.
    ///   - runner: The runner.
    /// - Returns: The run, also a run whose setup failed.
    /// - Throws: `INVALID_AGENT`, `NOT_FOUND`, `CATALOG_NOT_LOADED` or
    ///   `RUNNER_NOT_AVAILABLE`.
    private static func startHostRun(_ input: StartAgentInput, on runner: AgentRunner) async throws -> AgentRun {
        let name = input.name.text
        if let refusal = AgentsToolContext.promptRefusal(input.prompt) {
            throw refusal
        }
        let hostContext = AgentsToolContext(runner: runner)
        let folder = try hostContext.requestedFolder(at: input.workingDirectory).get()
        do {
            return try await runner.start(name, prompt: input.prompt, workingDirectory: folder)
        } catch {
            throw Self.error(of: error, in: hostContext)
        }
    }

    /// Gives the error of the endpoint for an error of a host-driven start.
    ///
    /// - Parameters:
    ///   - error: The error of ``AgentRunner/start(_:prompt:workingDirectory:)``.
    ///   - hostContext: The context of the host, for the agents that it can
    ///     start.
    /// - Returns: `RUNNER_NOT_AVAILABLE`, `CATALOG_NOT_LOADED`, `NOT_FOUND`,
    ///   or `INVALID_AGENT` for an agent that is off.
    private static func error(of error: AgentRunnerError, in hostContext: AgentsToolContext) -> any Error {
        switch error {
        case .stopped:
            AgentsGraphError.runnerNotAvailable
        case .catalogNotLoaded:
            AgentsGraphError.catalogNotLoaded
        case .unknownAgent(let name, _):
            AgentWorkRefusal.notFound(
                AgentsToolText.unknownAgent(name, available: hostContext.startableAgents().map(\.id)))
        case .disabledAgent(let name):
            AgentWorkRefusal.invalid(
                AgentsToolText.disabledAgent(name, available: hostContext.startableAgents().map(\.id)))
        }
    }
}

extension AgentsGraphContext {
    /// The catalog that gives the `agent` of a run, or `nil` before the
    /// first load of the registry: a run object then has no `agent`.
    var catalogOfRuns: AgentCatalog? {
        try? loadedCatalog()
    }
}
