import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Logging
import Metrics
import Testing
import Tracing

/// The parts of one `AgentRun` test: a scripted profile that records to a
/// temporary folder, a working directory that holds one `AGENTS.md`, and a
/// loaded registry.
///
/// Each harness has its own folders, thus tests that run in parallel do not
/// share files. The test calls `delete()` in a `defer`.
struct AgentRunHarness {
    /// The name of the agent-instructions file in the working directory.
    static let agentsMdName = "AGENTS.md"

    /// The text of the `AGENTS.md` file of the working directory.
    static let agentsMdText = "Project note from AGENTS.md: keep each change small."

    /// The name of the recordings folder in the scratch container.
    static let recordingsFolderName = "recordings"

    /// The settle period of the session of each run and of each root session
    /// of a test, in seconds.
    ///
    /// The tests drive the mail flow of `start agent`: `0` gives the pending
    /// envelope at once, also for a run that ends fast, and no test waits for
    /// `ToolMount.defaultInlineSettleGrace`. A test of the own output of a
    /// call that settles gives its own value.
    static let settleGrace: TimeInterval = 0

    /// The router of the scripted profile.
    let router: Router

    /// The scripted profile.
    let profile: LanguageModelProfile

    /// The script that each slot of the profile plays.
    let script: ScriptedAgentScript

    /// The registry that gives the definitions. It is loaded.
    let registry: AgentRegistry

    /// The skills registry of each run. The `skills` tool and the `skills:`
    /// preload read it.
    let skills: SkillsRegistry

    /// The `skills` tool of each run, made one time from ``skills``.
    let skillsTool: SkillsCatalogTool

    /// Makes the budget of each run.
    let budget: AgentEnvironment.BudgetFactory

    /// The tool catalog of each run. The `tools` key of an agent selects
    /// from it.
    let tools: ToolCatalog

    /// The tracer of the router and of each run, or `nil` for
    /// `InstrumentationSystem.tracer` at call time.
    let tracer: (any Tracer)?

    /// The logger of each run, or `nil` for a new
    /// `Logger(label: AgentsTelemetry.logLabel)` for each run.
    let logger: Logger?

    /// The metrics factory of each run, or `nil` for `MetricsSystem.factory`
    /// when each run ends.
    let metricsFactory: (any MetricsFactory)?

    /// The observer of the session events of each run, or `nil` for no
    /// observer.
    let runEventObserver: AgentEnvironment.RunEventObserver?

    /// The scratch folder. Its root is the working directory of each run.
    let scratch: TemporaryLayer

    /// The clock of the run plane of each session of the router. A copy of
    /// the harness (``withStandardModel(_:recorder:)``) gives it to its own router.
    let runClock: any RunClock

    /// The working directory of each run. It holds `AGENTS.md`.
    var workingDirectory: URL {
        scratch.root
    }

    /// The recordings root of the router.
    var recordingsDirectory: URL {
        scratch.container.appendingPathComponent(Self.recordingsFolderName, isDirectory: true)
    }

    /// The folder of the sessions of the router: `<recordingsDir>/<routerId>`.
    var sessionsDirectory: URL {
        recordingsDirectory.appendingPathComponent(router.id.description, isDirectory: true)
    }

    /// The environment of each run.
    var environment: AgentEnvironment {
        environment()
    }

    /// Makes the environment of each run with a depth limit and a limit of
    /// answers that mail alone starts.
    ///
    /// - Parameters:
    ///   - maxDepth: The depth limit of the runs. The default is
    ///     `AgentEnvironment.defaultMaxDepth`.
    ///   - mailOnlyAnswerLimit: The most answers in a row that mail alone
    ///     starts in the session of a run. The default is
    ///     `SessionConfiguration.defaultMailOnlyAnswerLimit`.
    ///   - inlineSettleGrace: The settle period of the session of each run.
    ///     The default is ``settleGrace``.
    ///   - runUserPresence: The user presence of the session of each run. The
    ///     default is `.headless`, the value of each run outside the tests.
    ///   - callerMail: The host mail route of the environment, or `nil` (the
    ///     default) for none.
    ///   - sessionEnding: The host closure that marks a session as ended, or
    ///     `nil` (the default) for none.
    ///   - instructionsPreamble: The text at the start of the instructions of
    ///     each run, or `nil` (the default) for none.
    ///   - runTemplateContext: The template context of the body of each run,
    ///     or `nil` (the default) for the context of the registry.
    ///   - personNoticeSink: The receiver of the person notices of the
    ///     session of each run. The default drops each notice.
    ///   - correctiveRetryCap: The corrective cap of the session of each run.
    ///     The default is `nil`, no cap.
    /// - Returns: The environment.
    func environment(
        maxDepth: Int = AgentEnvironment.defaultMaxDepth,
        mailOnlyAnswerLimit: Int = SessionConfiguration.defaultMailOnlyAnswerLimit,
        inlineSettleGrace: TimeInterval = settleGrace,
        runUserPresence: UserPresence = .headless,
        callerMail: AgentEnvironment.CallerMail? = nil,
        sessionEnding: AgentEnvironment.SessionEnding? = { _, _ in },
        instructionsPreamble: String? = nil,
        runTemplateContext: AgentEnvironment.RunTemplateContext? = nil,
        personNoticeSink: any PersonNoticeSink = DroppingPersonNoticeSink(),
        correctiveRetryCap: Int? = nil
    ) -> AgentEnvironment {
        var environment = AgentEnvironment(
            profile: profile, skills: skills, skillsTool: skillsTool,
            skillsVisibility: AgentEnvironment.defaultSkillsVisibility, workingDirectory: workingDirectory,
            tools: tools, defaultSlot: .standard, maxDepth: maxDepth,
            budget: budget, tracer: tracer, logger: logger,
            metricsFactory: metricsFactory, inlineSettleGrace: inlineSettleGrace,
            correctiveRetryCap: correctiveRetryCap,
            runEventObserver: runEventObserver, callerMail: callerMail, instructionsPreamble: instructionsPreamble,
            runTemplateContext: runTemplateContext, personNoticeSink: personNoticeSink)
        environment.sessionEnding = sessionEnding
        environment.mailOnlyAnswerLimit = mailOnlyAnswerLimit
        environment.runUserPresence = runUserPresence
        return environment
    }

    /// Makes a runner over the registry and the environment of the harness.
    ///
    /// - Parameters:
    ///   - maxDepth: The depth limit of the runs. The default is
    ///     `AgentEnvironment.defaultMaxDepth`.
    ///   - mailOnlyAnswerLimit: The most answers in a row that mail alone
    ///     starts in the session of a run. The default is
    ///     `SessionConfiguration.defaultMailOnlyAnswerLimit`.
    ///   - inlineSettleGrace: The settle period of the session of each run.
    ///     The default is ``settleGrace``.
    ///   - runUserPresence: The user presence of the session of each run. The
    ///     default is `.headless`.
    ///   - callerMail: The host mail route of the environment, or `nil` (the
    ///     default) for none.
    ///   - sessionEnding: The host closure that marks a session as ended, or
    ///     `nil` (the default) for none.
    ///   - instructionsPreamble: The text at the start of the instructions of
    ///     each run, or `nil` (the default) for none.
    ///   - runTemplateContext: The template context of the body of each run,
    ///     or `nil` (the default) for the context of the registry.
    /// - Returns: The runner.
    func makeRunner(
        maxDepth: Int = AgentEnvironment.defaultMaxDepth,
        mailOnlyAnswerLimit: Int = SessionConfiguration.defaultMailOnlyAnswerLimit,
        inlineSettleGrace: TimeInterval = settleGrace,
        runUserPresence: UserPresence = .headless,
        callerMail: AgentEnvironment.CallerMail? = nil,
        sessionEnding: AgentEnvironment.SessionEnding? = { _, _ in },
        instructionsPreamble: String? = nil,
        runTemplateContext: AgentEnvironment.RunTemplateContext? = nil
    ) -> AgentRunner {
        AgentRunner(
            registry: registry,
            environment: environment(
                maxDepth: maxDepth,
                mailOnlyAnswerLimit: mailOnlyAnswerLimit, inlineSettleGrace: inlineSettleGrace,
                runUserPresence: runUserPresence, callerMail: callerMail, sessionEnding: sessionEnding,
                instructionsPreamble: instructionsPreamble, runTemplateContext: runTemplateContext))
    }

    /// Makes a root session of a host on `model`, with ``settleGrace`` as its
    /// settle period.
    ///
    /// - Parameters:
    ///   - model: The slot model of the profile.
    ///   - instructions: The instructions of the session. It is also the key
    ///     of the play of the session in the script.
    ///   - tools: The tools of the session.
    ///   - inlineSettleGrace: The settle period of the session. The default
    ///     is ``settleGrace``.
    ///   - userPresence: The user presence of the session. The default is
    ///     `.headless`. A test that answers the questions of the runs gives
    ///     `.interactive`.
    /// - Returns: The session.
    static func makeRootSession(
        on model: RoutedLLM, instructions: String, tools: [any Tool],
        inlineSettleGrace: TimeInterval = settleGrace, userPresence: UserPresence = .headless
    ) -> any RoutedSession {
        model.makeSession(
            configuration: SessionConfiguration(
                instructions: instructions, workingDirectory: nil, tools: tools, inlineSettleGrace: inlineSettleGrace,
                correctiveRetryCap: nil, personNoticeSink: DroppingPersonNoticeSink(),
                userPresence: userPresence))
    }

    /// Makes a harness.
    ///
    /// - Parameters:
    ///   - script: The script that each slot of the profile plays.
    ///   - registry: The registry to load. The default is the fixture
    ///     library.
    ///   - skills: The skills registry of each run. The default has no
    ///     layers.
    ///   - budget: Makes the budget of each run. The default is
    ///     `AgentEnvironment.defaultBudget`.
    ///   - tools: The tool catalog of each run. The default is an empty
    ///     catalog.
    ///   - tracer: The tracer of the router and of each run, or `nil` (the
    ///     default) for `InstrumentationSystem.tracer` at call time. A test
    ///     that reads the spans of the sessions gives its tracer here,
    ///     because the pump of a session does not inherit a task-local
    ///     tracer.
    ///   - logger: The logger of each run, or `nil` (the default) for a new
    ///     `Logger(label: AgentsTelemetry.logLabel)` for each run. A test
    ///     that reads the log records of a child run gives its logger here,
    ///     because a child run starts under the detached pump of a session,
    ///     which does not inherit the log capture of the test.
    ///   - metricsFactory: The metrics factory of each run, or `nil` (the
    ///     default) for `MetricsSystem.factory` when each run ends. A test
    ///     that reads the metrics of a child run gives its factory here,
    ///     because a child run starts under the detached pump of a session,
    ///     which does not inherit the task-local factory of the test.
    ///   - runEventObserver: The observer of the session events of each run,
    ///     or `nil` (the default) for no observer.
    ///   - runClock: The clock of the run plane of each session of the
    ///     router. The default is the real time. A test that ends a settle
    ///     period with an advance of a `ManualRunClock` gives that clock here.
    ///   - recorder: The transcript recorder of the router, or `nil` (the
    ///     default) for the recorder of the Router over the recordings folder
    ///     of the harness. A test that holds a session at a record gives its
    ///     recorder here. A copy of the harness
    ///     (``withStandardModel(_:recorder:)``) uses the recorder of the Router,
    ///     unless the copy gets its own recorder.
    /// - Returns: The harness.
    /// - Throws: The error of the file system, of the profile, or of
    ///   `registry.load()`.
    static func make(
        script: ScriptedAgentScript,
        registry: AgentRegistry = AgentRegistry(stack: FixtureLibrary.stack(), watchService: nil),
        skills: SkillsRegistry = SkillsRegistry.makeEmpty(),
        budget: @escaping AgentEnvironment.BudgetFactory = AgentEnvironment.defaultBudget,
        tools: ToolCatalog = ToolCatalog(),
        tracer: (any Tracer)? = nil,
        logger: Logger? = nil,
        metricsFactory: (any MetricsFactory)? = nil,
        runEventObserver: AgentEnvironment.RunEventObserver? = nil,
        runClock: any RunClock = ContinuousRunClock(),
        recorder: (any TranscriptRecorder)? = nil
    ) async throws -> AgentRunHarness {
        let scratch = try TemporaryLayer.makeEmpty()
        try scratch.write(agentsMdText, at: agentsMdName)
        let (router, profile) = try await ScriptedProfile.make(
            script: script,
            recordingsDir: scratch.container.appendingPathComponent(recordingsFolderName, isDirectory: true),
            recorder: recorder, tracer: tracer, runClock: runClock)
        try await registry.load()
        let skillsTool = try await AgentEnvironment.makeSkillsTool(
            skills: skills, selectionModel: nil, catalogCharacterLimit: nil,
            visibility: AgentEnvironment.defaultSkillsVisibility, sandboxProbe: .live)
        return AgentRunHarness(
            router: router, profile: profile, script: script, registry: registry, skills: skills,
            skillsTool: skillsTool, budget: budget, tools: tools, tracer: tracer, logger: logger,
            metricsFactory: metricsFactory, runEventObserver: runEventObserver, scratch: scratch,
            runClock: runClock)
    }

    /// Makes a copy of the harness with a new router and a new profile whose
    /// `standard` slot holds `standard`. The copy records to the same
    /// recordings root and plays the same script. Thus a test restores a
    /// session of this harness while another model is resident in its slot.
    ///
    /// - Parameters:
    ///   - standard: The model of the `standard` slot of the copy.
    ///   - recorder: The transcript recorder of the router of the copy, or
    ///     `nil` (the default) for the recorder of the Router over the
    ///     recordings root. A test that holds a restore at a record gives its
    ///     recorder here.
    /// - Returns: The copy.
    /// - Throws: Whatever `Router.resolve(profile:reporting:)` throws.
    func withStandardModel(
        _ standard: ModelRef, recorder: (any TranscriptRecorder)? = nil
    ) async throws -> AgentRunHarness {
        let (router, profile) = try await ScriptedProfile.make(
            script: script, recordingsDir: recordingsDirectory, recorder: recorder, standard: standard,
            tracer: tracer, runClock: runClock)
        return AgentRunHarness(
            router: router, profile: profile, script: script, registry: registry, skills: skills,
            skillsTool: skillsTool, budget: budget, tools: tools, tracer: tracer, logger: logger,
            metricsFactory: metricsFactory, runEventObserver: runEventObserver, scratch: scratch,
            runClock: runClock)
    }

    /// Makes a temporary layer that holds `agentFiles` and a harness over it,
    /// runs `body` with the harness, then deletes the harness and the layer.
    ///
    /// - Parameters:
    ///   - agentFiles: The text of each file of the layer, by its path
    ///     relative to the root of the layer.
    ///   - plays: The plays of the script.
    ///   - tools: The tool catalog of each run. The default is an empty
    ///     catalog.
    ///   - runEventObserver: The observer of the session events of each run,
    ///     or `nil` (the default) for no observer.
    ///   - body: Reads the harness.
    /// - Returns: The value of `body`.
    /// - Throws: The error of the file system, of the harness, or of `body`.
    static func withLayer<Value>(
        holding agentFiles: [String: String],
        plays: [ScriptedAgentPlay],
        tools: ToolCatalog = ToolCatalog(),
        runEventObserver: AgentEnvironment.RunEventObserver? = nil,
        _ body: (AgentRunHarness) async throws -> Value
    ) async throws -> Value {
        let layer = try TemporaryLayer.make(holding: agentFiles)
        defer { try? layer.delete() }
        let harness = try await make(
            script: ScriptedAgentScript(plays), registry: AgentRegistry(layers: [layer.layer], watchService: nil), tools: tools,
            runEventObserver: runEventObserver)
        defer { try? harness.delete() }
        return try await body(harness)
    }

    /// Makes the request of a host-started run of `agent` with `prompt`.
    ///
    /// - Parameters:
    ///   - agent: The id of the agent in the registry.
    ///   - prompt: The prompt of the run.
    ///   - context: The context of the tool call that starts the run, or
    ///     `nil` for a host-driven run.
    ///   - agentsTool: Makes the `agents` tool, or `nil`.
    /// - Returns: The request, with depth one and no parent run.
    /// - Throws: The error of `#require` when the registry has no such agent.
    func request(
        _ agent: String,
        prompt: String,
        context: ToolContext? = nil,
        agentsTool: AgentRunRequest.AgentsToolMaker? = nil
    ) throws -> AgentRunRequest {
        let definition = try #require(registry.catalog().definition(named: agent))
        return AgentRunRequest(
            definition: definition, prompt: prompt, context: context,
            inheritedSlot: environment.defaultSlot, depth: AgentRunner.hostDepth, parent: nil,
            agentsTool: agentsTool)
    }

    /// Makes the run of `request` over the environment of the harness, and
    /// does not begin its answers.
    ///
    /// - Parameter request: The inputs of the run.
    /// - Returns: The run, when `AgentRun.make` returns.
    func makeRun(_ request: AgentRunRequest) async -> AgentRun {
        await AgentRun.make(request, environment: environment, renderer: AgentBodyRenderer(registry: registry))
    }

    /// Starts a host-started run of `agent` with `prompt`: it makes the run,
    /// then begins its answers.
    ///
    /// - Parameters:
    ///   - agent: The id of the agent in the registry.
    ///   - prompt: The prompt of the run.
    ///   - context: The context of the tool call that starts the run, or
    ///     `nil` for a host-driven run.
    ///   - agentsTool: Makes the `agents` tool, or `nil`.
    /// - Returns: The run, when its answers began.
    /// - Throws: The error of `#require` when the registry has no such agent.
    func start(
        _ agent: String,
        prompt: String,
        context: ToolContext? = nil,
        agentsTool: AgentRunRequest.AgentsToolMaker? = nil
    ) async throws -> AgentRun {
        let request = try self.request(agent, prompt: prompt, context: context, agentsTool: agentsTool)
        let run = await makeRun(request)
        run.begin(request, environment: environment)
        return run
    }

    /// Removes the folders of the harness.
    ///
    /// - Throws: The error of the file system.
    func delete() throws {
        try scratch.delete()
    }
}
