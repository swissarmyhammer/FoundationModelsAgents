import Foundation
import FoundationModelsExtras
import GraphQL
import ULID

@testable import FoundationModelsAgents

/// The `agents` endpoint of a registry, and a runner over that registry with
/// a manual clock, for the suites of the schedules of the endpoint.
struct ScheduleGraphFixture {
    /// The agent of each task, which the fixture library has.
    static let agent = "code-reviewer"

    /// The prompt of each task. Its play ends at once.
    static let prompt = "schedule-graph: review the open changes"

    /// The final text of each firing.
    static let report = "The changes are correct."

    /// The start time of the clock.
    static let start = Date(timeIntervalSince1970: 1_794_000_000)

    /// The seconds between two firings of a task.
    static let interval: TimeInterval = 600

    /// The query of each field of one schedule.
    static let scheduleQuery = "query($id: ID!) { schedule(id: $id) \(scheduleFields) }"

    /// The selection of each field of a `Schedule`.
    static let scheduleFields = """
        { id sessionId title agent prompt schedule timeZone until count enabled state endReason nextFiring \
        runCount skippedCount missedCount lastResult }
        """

    /// The run harness, with the registry of the endpoint.
    let harness: AgentRunHarness

    /// The clock of each runner.
    let clock = ManualScheduleClock(start: start)

    /// The one endpoint of the registry.
    let graph: AgentsGraph

    /// The first runner over the registry.
    let runner: AgentRunner

    /// Makes the fixture.
    ///
    /// - Returns: The fixture. The test deletes it.
    /// - Throws: The error of the harness, or of the schema build.
    static func make() async throws -> ScheduleGraphFixture {
        let harness = try await AgentRunHarness.make(
            script: ScriptedAgentScript([ScriptedAgentPlay(key: prompt, steps: [.finalText(report)])]))
        do {
            return ScheduleGraphFixture(harness: harness, graph: try harness.registry.agentsGraph())
        } catch {
            try? harness.delete()
            throw error
        }
    }

    /// Makes the first runner.
    ///
    /// - Parameters:
    ///   - harness: The run harness.
    ///   - graph: The endpoint of the registry of `harness`.
    private init(harness: AgentRunHarness, graph: AgentsGraph) {
        self.harness = harness
        self.graph = graph
        runner = Self.makeRunner(harness, clock: clock)
    }

    /// Makes a runner over the registry of `harness`.
    ///
    /// - Parameters:
    ///   - harness: The run harness.
    ///   - clock: The clock of the runner.
    /// - Returns: The runner.
    static func makeRunner(_ harness: AgentRunHarness, clock: ManualScheduleClock) -> AgentRunner {
        AgentRunner(
            registry: harness.registry,
            environment: harness.environment(
                callerMail: { _, _, _ in MailID() }),
            scheduleClock: clock)
    }

    /// Makes one more runner over the registry.
    ///
    /// - Returns: The runner.
    func makeRunner() -> AgentRunner {
        Self.makeRunner(harness, clock: clock)
    }

    /// Deletes the folders of the harness.
    func delete() {
        try? harness.delete()
    }

    /// Adds a task.
    ///
    /// - Parameters:
    ///   - runner: The runner, or `nil` for the first runner.
    ///   - owner: The session that owns the task, or `nil` for the host.
    ///   - count: The count of firings, or `nil`.
    ///   - name: The name of the task, or `nil` for a made name.
    /// - Returns: The task.
    func schedule(
        on runner: AgentRunner? = nil, owner: ULID?, count: Int? = nil, name: String? = nil
    ) async -> AgentScheduledTask {
        await (runner ?? self.runner).schedule(
            AgentScheduleRequest(
                agent: Self.agent, prompt: Self.prompt, spec: .interval(seconds: Int(Self.interval)), count: count,
                name: name, owner: owner))
    }

    // MARK: - Calls

    /// Runs one document.
    ///
    /// - Parameters:
    ///   - document: The GraphQL document.
    ///   - variables: The values of its variables.
    ///   - viewer: The client, or `nil` for the agent.
    /// - Returns: The parsed response.
    /// - Throws: The fault of the endpoint, or a failed requirement.
    func run(
        _ document: String, variables: [String: Map] = [:], viewer: GraphQLViewer? = nil
    ) async throws -> GraphQLReply {
        try await AgentsGraphFixture.run(document, variables: variables, on: graph, viewer: viewer)
    }

    /// Queries one schedule with each field.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The object of the response.
    /// - Throws: The fault of the endpoint, or a failed requirement when the
    ///   response has no object.
    func schedule(id: ULID) async throws -> [String: Any] {
        try await run(Self.scheduleQuery, variables: ["id": .string(id.description)]).object("schedule")
    }

    /// Queries `scheduleCursor`.
    ///
    /// - Returns: The cursor of the newest change of the schedules.
    /// - Throws: The fault of the endpoint, or a failed requirement.
    func cursor() async throws -> String {
        try await ChangeEvent.cursor(of: graph, field: ChangeEvent.scheduleCursorKey)
    }

    /// Gives the first event of `scheduleChanges` after a cursor.
    ///
    /// - Parameter start: The cursor to resume after.
    /// - Returns: The event.
    /// - Throws: The fault of the endpoint, or a failed requirement when the
    ///   stream ends with no event.
    func firstEvent(after start: String) async throws -> ChangeEvent {
        try await ChangeEvent.first(after: start, of: graph, field: ChangeEvent.scheduleChangesKey)
    }

    /// Gives each event of `scheduleChanges` after `start`, through the event of `end`, from the
    /// buffer of the change log (``ChangeEvent/events(after:through:of:field:)``).
    ///
    /// - Parameters:
    ///   - start: The cursor to resume after.
    ///   - end: The cursor of the last event, which ``cursor()`` gave before the call.
    /// - Returns: The events, oldest first.
    /// - Throws: The fault of the endpoint, or a failed requirement when the stream ends before
    ///   the event of `end`.
    func events(after start: String, through end: String) async throws -> [ChangeEvent] {
        try await ChangeEvent.events(after: start, through: end, of: graph, field: ChangeEvent.scheduleChangesKey)
    }
}
