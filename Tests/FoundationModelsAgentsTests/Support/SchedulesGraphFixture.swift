import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL

/// The `schedules` endpoint over the scheduler of a ``SchedulesToolHarness``:
/// a user layer and a project layer, a started scheduler of this Mac, a
/// manual clock, and a seam that records each firing.
struct SchedulesGraphFixture {
    /// The fields of a `Schedule` that a query selects.
    static let scheduleFields = """
        { id title schedule scheduleText timeZone agent prompt until count enabled tags folder machine notify \
        layer { name root } state endReason nextFiring lastFiring lastResult liveRunId runCount skippedCount \
        missedCount diagnostics { code message } trashID trashedAt uncovered { id } }
        """

    /// The query of one schedule by its id.
    static let scheduleQuery = "query($id: ID!) { schedule(id: $id) \(scheduleFields) }"

    /// The harness of the scheduler and its layers.
    let harness: SchedulesToolHarness

    /// The endpoint.
    let graph: SchedulesGraph

    /// Makes the endpoint over a new harness.
    ///
    /// - Parameters:
    ///   - files: The files of the user layer, by path.
    ///   - projectFiles: The files of the project layer, by path.
    /// - Returns: The fixture. The test calls ``tearDown()``.
    /// - Throws: The error of the harness, or of the schema build.
    static func make(
        _ files: [String: String] = [:], projectFiles: [String: String] = [:]
    ) async throws -> SchedulesGraphFixture {
        let harness = try await SchedulesToolHarness.make(files, projectFiles: projectFiles)
        do {
            let graph = try SchedulesGraph(runner: harness.runner, machineName: SchedulesToolHarness.machineName)
            return SchedulesGraphFixture(harness: harness, graph: graph)
        } catch {
            await harness.tearDown()
            throw error
        }
    }

    /// Makes a `schedules` tool over the scheduler of the harness that has
    /// the endpoint of this fixture, thus it gives the group `schedules`.
    ///
    /// - Returns: The tool.
    /// - Throws: The error of `SchedulesTool.make`.
    func toolWithGroup() throws -> SchedulesTool {
        try SchedulesTool.make(
            runner: harness.runner, machineName: SchedulesToolHarness.machineName,
            sessionFolder: SchedulesToolHarness.sessionFolder, graph: graph)
    }

    /// Makes the endpoint over a user layer that holds one schedule file.
    ///
    /// - Parameters:
    ///   - lines: The lines of the frontmatter of the schedule.
    ///   - id: The id of the schedule.
    /// - Returns: The fixture.
    /// - Throws: The error of ``make(_:projectFiles:)``.
    static func make(holding lines: [String], id: String = ScheduleFixture.id) async throws -> SchedulesGraphFixture {
        try await make([ScheduleFixture.documentPath(of: id): ScheduleFixture.text(lines)])
    }

    /// Runs one document.
    ///
    /// - Parameters:
    ///   - document: The GraphQL document.
    ///   - variables: The values of its variables.
    ///   - viewer: The client, or `nil` for a model. The default is the
    ///     person of the test (`GraphQLViewer.testPerson`). A call with `nil`
    ///     runs in a `ToolContext`, or the gate refuses each mutation.
    /// - Returns: The parsed response.
    /// - Throws: The fault of the endpoint, or a failed requirement.
    func run(
        _ document: String, variables: [String: Map] = [:], viewer: GraphQLViewer? = .testPerson
    ) async throws -> GraphQLReply {
        try GraphQLReply(
            await graph.execute(query: document, variables: variables, operationName: nil, viewer: viewer))
    }

    /// Queries one schedule with each field.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The response.
    /// - Throws: The fault of the endpoint, or a failed requirement.
    func schedule(_ id: String = ScheduleFixture.id) async throws -> GraphQLReply {
        try await run(Self.scheduleQuery, variables: ["id": .string(id)])
    }

    /// Runs one mutation with one `input`.
    ///
    /// - Parameters:
    ///   - field: The mutation, for example `addSchedule`.
    ///   - input: The fields of the input.
    ///   - selection: The selection of the result.
    ///   - viewer: The client, or `nil` for a model. The default is the
    ///     person of the test (`GraphQLViewer.testPerson`). A call with `nil`
    ///     runs in a `ToolContext`, or the gate refuses each mutation.
    /// - Returns: The response.
    /// - Throws: The fault of the endpoint, or a failed requirement.
    func mutate(
        _ field: String, _ input: [String: Map], selection: String = "{ id }", viewer: GraphQLViewer? = .testPerson
    ) async throws -> GraphQLReply {
        let type = field.prefix(1).uppercased() + field.dropFirst() + "Input"
        return try await run(
            "mutation($input: \(type)!) { \(field)(input: $input) \(selection) }",
            variables: AgentsGraphMutationTests.input(input), viewer: viewer)
    }

    /// Stops the scheduler and removes the layers.
    func tearDown() async {
        await harness.tearDown()
    }
}
