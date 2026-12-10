import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing
import ULID

/// Pins the `folder` default of a new schedule of the user layer: a model that
/// adds a schedule gets the working directory of its own session
/// (`ToolContext.workingDirectory`), through each door. A call with no
/// `ToolContext` (a person) gets no default from a session, and a stated
/// `folder` wins.
@Suite("The folder default of a schedule that a model adds")
struct ScheduleFolderDefaultTests {
    /// The input of a new schedule, with no `folder`.
    private static let newInput: [String: Map] = [
        "id": .string(ScheduleFixture.id), "schedule": .string(ScheduleFixture.cron),
        "prompt": .string("Write the report."), "timeZone": .string("UTC")
    ]

    /// The `addSchedule` mutation, under the alias that the composed
    /// namespace gives a field of the group.
    private static let addDocument =
        "mutation($input: AddScheduleInput!) { add: addSchedule(input: $input) { id } }"

    /// The working directory of the session of the model.
    private static let modelFolder = URL(filePath: "/tmp/schedule-folder-model", directoryHint: .isDirectory)

    /// A folder that the call states.
    private static let statedFolder = URL(filePath: "/tmp/schedule-folder-stated", directoryHint: .isDirectory)

    /// The path of the `folder` of the schedule of the fixture after a write.
    ///
    /// - Parameter fixture: The fixture.
    /// - Returns: The path, or `nil` for no folder.
    private static func folder(in fixture: SchedulesGraphFixture) -> String? {
        fixture.harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id)?.folder?.path
    }

    /// The input with a stated `folder`, or with none.
    ///
    /// - Parameter isStated: `true` to state ``statedFolder``.
    /// - Returns: The input.
    private static func input(isStated: Bool) -> [String: Map] {
        guard isStated else { return newInput }
        return newInput.merging(["folder": .string(statedFolder.path)]) { $1 }
    }

    /// The folder that a call expects: the stated one, else the folder of
    /// the session of the model.
    ///
    /// - Parameter isStated: `true` when the call states ``statedFolder``.
    /// - Returns: The path.
    private static func expected(isStated: Bool) -> String {
        (isStated ? statedFolder : modelFolder).path
    }

    @Test(
        "the schedules tool as a model: folder is the folder of the session of the model, and a stated folder wins",
        arguments: [false, true])
    func toolDoorGivesTheFolderOfTheModel(isStated: Bool) async throws {
        let fixture = try await SchedulesGraphFixture.make()
        var fields: [String: Any] = [
            "id": ScheduleFixture.id, "schedule": ScheduleFixture.cron, "prompt": "Write the report.",
            "timeZone": "UTC"
        ]
        fields["folder"] = isStated ? Self.statedFolder.path : nil

        let answer = try await ToolContext.$current.withValue(.testModelCall(workingDirectory: Self.modelFolder)) {
            try await fixture.harness.perform("add schedule", fields)
        }
        let folder = Self.folder(in: fixture)
        await fixture.tearDown()

        #expect(folder == Self.expected(isStated: isStated), "\(answer)")
    }

    @Test(
        "graphql, the group of the composed namespace, as a model: folder is the folder of the session of the model",
        arguments: [false, true])
    func groupDoorGivesTheFolderOfTheModel(isStated: Bool) async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let group = try #require(try fixture.toolWithGroup().graphQLGroups.first)
        let session = ULID()

        let text = try await ToolContext.$current.withValue(
            .testModelCall(in: session, workingDirectory: Self.modelFolder)
        ) {
            try await group.endpoint(session.description).execute(
                query: Self.addDocument, variables: AgentsGraphMutationTests.input(Self.input(isStated: isStated)),
                operationName: nil, viewer: nil)
        }
        let folder = Self.folder(in: fixture)
        await fixture.tearDown()

        #expect(try GraphQLReply(text).codes.isEmpty, "\(text)")
        #expect(folder == Self.expected(isStated: isStated), "\(text)")
    }

    @Test(
        "the direct endpoint as a model: folder is the folder of the session of the model, and a stated folder wins",
        arguments: [false, true])
    func directDoorGivesTheFolderOfTheModel(isStated: Bool) async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await ToolContext.$current.withValue(.testModelCall(workingDirectory: Self.modelFolder)) {
            try await fixture.run(
                Self.addDocument, variables: AgentsGraphMutationTests.input(Self.input(isStated: isStated)),
                viewer: nil)
        }
        let folder = Self.folder(in: fixture)
        await fixture.tearDown()

        #expect(reply.codes.isEmpty, "\(reply.text)" as Comment)
        #expect(folder == Self.expected(isStated: isStated), "\(reply.text)" as Comment)
    }

    @Test("a person's call through the endpoint, with a viewer and no ToolContext, gets no folder")
    func personGetsNoFolder() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.run(
            Self.addDocument, variables: AgentsGraphMutationTests.input(Self.input(isStated: false)),
            viewer: .testPerson)
        let folder = Self.folder(in: fixture)
        await fixture.tearDown()

        #expect(reply.codes.isEmpty, "\(reply.text)" as Comment)
        #expect(folder == nil)
    }
}
