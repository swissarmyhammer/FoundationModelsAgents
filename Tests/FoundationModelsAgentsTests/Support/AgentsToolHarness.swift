import Foundation
import FoundationModels
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Logging
import Metrics
import Tracing

@testable import FoundationModelsAgents

/// An `agents` tool that `AgentsTool.make` made over a loaded registry, and
/// the run harness that holds its runner.
///
/// The tests of the tool surface read the description and the schema, and
/// start no run: their script is empty. The tests of the operations give a
/// script with a play for each run and each root session. The test calls
/// `delete()` in a `defer`.
struct AgentsToolHarness {
    /// The run harness that holds the profile and the registry of the runner.
    let runHarness: AgentRunHarness

    /// The runner that owns each run that the tool starts.
    let runner: AgentRunner

    /// The tool that `AgentsTool.make` made.
    let tool: AgentsTool

    /// Loads `registry`, makes a runner over it, and makes the tool.
    ///
    /// - Parameters:
    ///   - script: The script that each slot of the profile plays. The
    ///     default is an empty script.
    ///   - registry: The registry of the runner. The default is the fixture
    ///     library.
    ///   - allowedNames: The names of `Agent(a, b)`, or `nil` for all agents.
    ///   - catalogCharacterLimit: The most characters that the agent list of
    ///     the description can have, or `nil` for the full list.
    ///   - grant: The operations that the tool gives. The default is
    ///     `.full`.
    ///   - telemetry: The tracer, the logger and the metrics factory of the
    ///     router and of each run. The default has none of them.
    ///   - runEventObserver: The observer of the session events of each run.
    ///     The default is none.
    ///   - runClock: The clock of the run plane of each session of the
    ///     router. The default is the real time.
    ///   - sessionEnding: The closure of the host that marks the end of the
    ///     session of a run. The default does nothing.
    /// - Returns: The harness.
    /// - Throws: The error of the run harness, or of `AgentsTool.make`.
    static func make(
        script: ScriptedAgentScript = ScriptedAgentScript([]),
        registry: AgentRegistry = AgentRegistry(stack: FixtureLibrary.stack(), watchService: nil),
        allowedNames: [String]? = nil,
        catalogCharacterLimit: Int? = nil,
        grant: AgentsToolContext.Grant = .full,
        telemetry: HarnessTelemetry = HarnessTelemetry(),
        runEventObserver: AgentEnvironment.RunEventObserver? = nil,
        runClock: any RunClock = ContinuousRunClock(),
        sessionEnding: AgentEnvironment.SessionEnding? = { _, _ in }
    ) async throws -> AgentsToolHarness {
        let runHarness = try await AgentRunHarness.make(
            script: script, registry: registry, tracer: telemetry.tracer, logger: telemetry.logger,
            metricsFactory: telemetry.metricsFactory, runEventObserver: runEventObserver, runClock: runClock)
        let runner = runHarness.makeRunner(sessionEnding: sessionEnding)
        let context = AgentsToolContext(
            runner: runner, allowedNames: allowedNames, parent: nil, callerLink: nil, grant: grant)
        do {
            let tool = try await AgentsTool.make(context: context, catalogCharacterLimit: catalogCharacterLimit)
            return AgentsToolHarness(runHarness: runHarness, runner: runner, tool: tool)
        } catch {
            try? runHarness.delete()
            throw error
        }
    }

    /// Makes the tool over an empty layer: a catalog with no agent.
    ///
    /// - Returns: The harness and the empty layer. The test deletes both.
    /// - Throws: The error of the file system, or of `make`.
    static func makeEmpty() async throws -> (harness: AgentsToolHarness, layer: TemporaryLayer) {
        let layer = try TemporaryLayer.makeEmpty()
        do {
            return (try await make(registry: AgentRegistry(layers: [layer.layer], watchService: nil)), layer)
        } catch {
            try? layer.delete()
            throw error
        }
    }

    /// Calls the tool with the op `operation` and the fields `fields`, as a
    /// model does, outside a Router session.
    ///
    /// - Parameters:
    ///   - operation: The `op` of the payload, for example `start agent`.
    ///   - fields: The other fields of the payload.
    /// - Returns: The answer of the tool.
    /// - Throws: The error of `AgentsTool.call(arguments:)`.
    func call(_ operation: String, _ fields: [String: String] = [:]) async throws -> String {
        try await tool.call(arguments: Self.payload(operation, fields))
    }

    /// Makes the payload of an op and its fields, the one form that
    /// ``call(_:_:)`` and ``perform(_:_:)`` send.
    ///
    /// - Parameters:
    ///   - operation: The `op` of the payload.
    ///   - fields: The other fields of the payload. An `op` field gives way
    ///     to `operation`.
    /// - Returns: The payload.
    private static func payload(_ operation: String, _ fields: [String: String]) -> GeneratedContent {
        let properties = fields.merging(["op": operation]) { _, operation in operation }
            .lazy.map { field -> (String, any ConvertibleToGeneratedContent) in (field.key, field.value) }
        return GeneratedContent(properties: Array(properties), uniquingKeysWith: { _, last in last })
    }

    /// Runs the op `operation` with the fields `fields` through
    /// `OperationTool.perform(_:)`, the path of a GraphQL resolver: a
    /// GraphQL-only operation runs, and a model call does not run it. The op
    /// is read as `AgentsTool.call(arguments:)` reads it
    /// (`AgentsTool.resolvingOp(in:)`), the JSON string of the answer is
    /// decoded, as that call decodes it, and a refusal gives its text
    /// (``OperationRefusal``).
    ///
    /// - Parameters:
    ///   - operation: The `op` of the payload, for example `add agent`.
    ///   - fields: The other fields of the payload.
    /// - Returns: The plain-text answer of the operation, or the text of the
    ///   refusal.
    /// - Throws: The error of the operation.
    func perform(_ operation: String, _ fields: [String: String] = [:]) async throws -> String {
        try await perform(arguments: Self.payload(operation, fields))
    }

    /// Runs a payload through `OperationTool.perform(_:)`, as
    /// ``perform(_:_:)`` does.
    ///
    /// - Parameter arguments: The payload.
    /// - Returns: The plain-text answer of the operation, or the text of the
    ///   refusal.
    /// - Throws: The error of the operation.
    func perform(arguments: GeneratedContent) async throws -> String {
        let answer = try await OperationRefusal.text {
            try await tool.operationTool.perform(AgentsTool.resolvingOp(in: arguments))
        }
        return (try? JSONDecoder().decode(String.self, from: Data(answer.utf8))) ?? answer
    }

    /// Calls the tool with the fields `fields` and no `op`, as a model does
    /// that leaves the op out.
    ///
    /// - Parameter fields: The fields of the payload.
    /// - Returns: The answer of the tool.
    /// - Throws: The error of `AgentsTool.call(arguments:)`.
    func callWithNoOp(_ fields: [String: String]) async throws -> String {
        let properties = fields.map { field -> (String, any ConvertibleToGeneratedContent) in (field.key, field.value) }
        return try await tool.call(
            arguments: GeneratedContent(properties: properties, uniquingKeysWith: { _, last in last }))
    }

    /// Removes the folders of the run harness.
    ///
    /// - Throws: The error of the file system.
    func delete() throws {
        try runHarness.delete()
    }
}

/// The telemetry that a test gives to ``AgentsToolHarness/make(script:registry:allowedNames:catalogCharacterLimit:grant:telemetry:)``.
///
/// A test that reads the telemetry of a root session or of a child run gives
/// the telemetry of its capture here. The pump of a session is a detached
/// task, which does not inherit the task-local values of the capture.
struct HarnessTelemetry {
    /// The tracer of the router and of each run, or `nil` for
    /// `InstrumentationSystem.tracer` at call time.
    var tracer: (any Tracer)?

    /// The logger of each run, or `nil` for a new logger for each run.
    var logger: Logger?

    /// The metrics factory of each run, or `nil` for `MetricsSystem.factory`.
    var metricsFactory: (any MetricsFactory)?
}
