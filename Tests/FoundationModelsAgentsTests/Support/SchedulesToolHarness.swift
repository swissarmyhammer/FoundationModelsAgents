import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras

/// The `schedules` tool over a user layer and a project layer, with a started
/// scheduler of this Mac.
///
/// The clock is a `ManualScheduleClock` that no test moves unless it says so,
/// and the seam of the firings is a `RecordingFiringStarter`. The registry
/// does not watch: each write of the tool reloads it.
struct SchedulesToolHarness {
    /// The id of this Mac.
    static let machine = "this-mac-hash"

    /// The display name of this Mac.
    static let machineName = "Studio"

    /// The folder of the session that holds the tool.
    static let sessionFolder = URL(filePath: "/tmp/schedules-tool-session", directoryHint: .isDirectory)

    /// The start time of the clock, in seconds after 1970: 2027-01-15T08:00:00Z,
    /// a Friday before 09:00 UTC. Thus the weekday cron of `ScheduleFixture`
    /// fires next at 09:00 UTC on the same day, and no test waits for it.
    private static let startSeconds: TimeInterval = 1_800_000_000

    /// The start time of the clock: 2027-01-15T08:00:00Z.
    static let start = Date(timeIntervalSince1970: startSeconds)

    /// The user layer.
    let user: TemporaryLayer

    /// The project layer.
    let project: TemporaryLayer

    /// The registry over the two layers.
    let registry: AgentRegistry

    /// The seam that records each firing.
    let starter: RecordingFiringStarter

    /// The store of the records.
    let store: InMemoryScheduleStateStore

    /// The clock.
    let clock: ManualScheduleClock

    /// The scheduler of this Mac.
    let runner: ScheduleRunner

    /// The tool.
    let tool: SchedulesTool

    /// Makes the tool over two layers, loads the registry, and starts the
    /// scheduler.
    ///
    /// - Parameters:
    ///   - files: The files of the user layer, by path.
    ///   - projectFiles: The files of the project layer, by path.
    ///   - records: The records of the last process.
    /// - Returns: The harness. The test calls ``tearDown()``.
    /// - Throws: The error of the file system, the load or the store.
    static func make(
        _ files: [String: String] = [:], projectFiles: [String: String] = [:], records: [ScheduleRecord] = []
    ) async throws -> SchedulesToolHarness {
        let user = try TemporaryLayer.make(holding: files)
        let project = try TemporaryLayer.make(holding: projectFiles)
        let registry = AgentRegistry(layers: [user.userLayer, project.layer], watchService: nil)
        try await registry.load()
        let starter = RecordingFiringStarter()
        let store = InMemoryScheduleStateStore(records: records)
        let clock = ManualScheduleClock(start: start)
        let runner = ScheduleRunner(
            registry: registry, machine: machine, machineName: machineName, store: store, starter: starter,
            clock: clock)
        try await runner.start()
        let tool = try SchedulesTool.make(runner: runner, machineName: machineName, sessionFolder: sessionFolder)
        return SchedulesToolHarness(
            user: user, project: project, registry: registry, starter: starter, store: store, clock: clock,
            runner: runner, tool: tool)
    }

    /// Makes the tool over a user layer that holds one schedule file.
    ///
    /// - Parameters:
    ///   - lines: The lines of the frontmatter of the schedule.
    ///   - id: The id of the schedule.
    /// - Returns: The harness.
    /// - Throws: The error of ``make(_:projectFiles:records:)``.
    static func make(holding lines: [String], id: String = ScheduleFixture.id) async throws -> SchedulesToolHarness {
        try await make([ScheduleFixture.documentPath(of: id): ScheduleFixture.text(lines)])
    }

    /// The lines of a schedule of this Mac that fires each day at 09:00 UTC.
    static let ownLines = [ScheduleFixture.scheduleLine, "timeZone: UTC", "machine: \(machine)"]

    /// Calls the tool with a JSON payload.
    ///
    /// - Parameters:
    ///   - op: The op.
    ///   - fields: The other fields: texts, numbers, flags and lists.
    /// - Returns: The answer.
    /// - Throws: The error of the tool.
    func call(_ op: String, _ fields: [String: Any] = [:]) async throws -> String {
        try await send(fields.merging(["op": op]) { _, op in op })
    }

    /// Calls the tool with a JSON payload that has no `op`.
    ///
    /// - Parameter fields: The fields.
    /// - Returns: The answer.
    /// - Throws: The error of the tool.
    func callWithNoOp(_ fields: [String: Any]) async throws -> String {
        try await send(fields)
    }

    /// Runs an operation through `OperationTool.perform(_:)`, the path of a
    /// GraphQL resolver. Each operation of the tool is in GraphQL only, thus a
    /// model call does not run it.
    ///
    /// - Parameters:
    ///   - op: The op.
    ///   - fields: The other fields: texts, numbers, flags and lists.
    /// - Returns: The plain-text answer of the operation, or the text of the
    ///   refusal (``OperationRefusal``).
    /// - Throws: The error of the operation.
    func perform(_ op: String, _ fields: [String: Any] = [:]) async throws -> String {
        try await performPayload(fields.merging(["op": op]) { _, op in op })
    }

    /// Runs a payload with no `op` through `OperationTool.perform(_:)`.
    ///
    /// - Parameter fields: The fields.
    /// - Returns: The plain-text answer of the operation, or the text of the
    ///   refusal (``OperationRefusal``).
    /// - Throws: The error of the operation.
    func performWithNoOp(_ fields: [String: Any]) async throws -> String {
        try await performPayload(fields)
    }

    /// Encodes a payload as JSON, and calls the tool with it.
    ///
    /// - Parameter payload: The fields of the call.
    /// - Returns: The answer.
    /// - Throws: The error of the encoder or of the tool.
    private func send(_ payload: [String: Any]) async throws -> String {
        try await tool.call(arguments: Self.content(of: payload))
    }

    /// Encodes a payload as JSON, and runs it through
    /// `OperationTool.perform(_:)`. The JSON string of the answer is decoded,
    /// as `SchedulesTool.call(arguments:)` decodes it.
    ///
    /// - Parameter payload: The fields of the call.
    /// - Returns: The plain-text answer, or the text of the refusal.
    /// - Throws: The error of the encoder, or the error of the operation.
    private func performPayload(_ payload: [String: Any]) async throws -> String {
        let content = try Self.content(of: payload)
        let answer = try await OperationRefusal.text { try await tool.operationTool.perform(content) }
        return (try? JSONDecoder().decode(String.self, from: Data(answer.utf8))) ?? answer
    }

    /// Encodes a payload as JSON content.
    ///
    /// - Parameter payload: The fields of the call.
    /// - Returns: The content.
    /// - Throws: The error of the encoder.
    private static func content(of payload: [String: Any]) throws -> GeneratedContent {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try GeneratedContent(json: String(decoding: data, as: UTF8.self))
    }

    /// The text of the file of a schedule in the user layer.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The text.
    /// - Throws: The error of the file system.
    func userText(of id: String = ScheduleFixture.id) throws -> String {
        try user.text(at: ScheduleFixture.documentPath(of: id))
    }

    /// Stops the scheduler, ends each run, and removes the layers.
    func tearDown() async {
        await runner.stop()
        starter.finishAll()
        try? user.delete()
        try? project.delete()
    }
}
