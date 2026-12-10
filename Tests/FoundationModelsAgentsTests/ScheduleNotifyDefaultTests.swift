import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing
import ULID

/// Pins the `notify` default of a new schedule: a model that adds a schedule
/// gets the result of each firing as mail in its own session, through each
/// door. A call with no `ToolContext` (a person) gets no default, and a
/// stated `notify` wins.
@Suite("The notify default of a schedule that a model adds")
struct ScheduleNotifyDefaultTests {
    /// The input of a new schedule, with no `notify`.
    private static let newInput: [String: Map] = [
        "id": .string(ScheduleFixture.id), "schedule": .string(ScheduleFixture.cron),
        "prompt": .string("Write the report."), "timeZone": .string("UTC")
    ]

    /// The `addSchedule` mutation, under the alias that the composed
    /// namespace gives a field of the group.
    private static let addDocument =
        "mutation($input: AddScheduleInput!) { add: addSchedule(input: $input) { id } }"

    /// The `notify` of the schedule of the fixture after a write.
    ///
    /// - Parameter fixture: The fixture.
    /// - Returns: The session that gets the mail, or `nil`.
    private static func notify(in fixture: SchedulesGraphFixture) -> ULID? {
        fixture.harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id)?.notify
    }

    /// The input with a stated `notify`, or with none.
    ///
    /// - Parameter notify: The stated session, or `nil`.
    /// - Returns: The input.
    private static func input(notify: ULID?) -> [String: Map] {
        guard let notify else { return newInput }
        return newInput.merging(["notify": .string(notify.description)]) { $1 }
    }

    @Test("the schedules tool as a model: notify is the session of the model, and a stated notify wins",
          arguments: [false, true])
    func toolDoorGivesTheSessionOfTheModel(isStated: Bool) async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let session = ULID()
        let stated = isStated ? ULID() : nil
        var fields: [String: Any] = [
            "id": ScheduleFixture.id, "schedule": ScheduleFixture.cron, "prompt": "Write the report.",
            "timeZone": "UTC"
        ]
        fields["notify"] = stated?.description

        let answer = try await ToolContext.$current.withValue(.testModelCall(in: session)) {
            try await fixture.harness.perform("add schedule", fields)
        }
        let notify = Self.notify(in: fixture)
        await fixture.tearDown()

        #expect(notify == (stated ?? session), "\(answer)")
    }

    @Test("graphql, the group of the composed namespace, as a model: notify is the session of the model, and a stated notify wins",
          arguments: [false, true])
    func groupDoorGivesTheSessionOfTheModel(isStated: Bool) async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let group = try #require(try fixture.toolWithGroup().graphQLGroups.first)
        let session = ULID()
        let stated = isStated ? ULID() : nil

        let text = try await ToolContext.$current.withValue(.testModelCall(in: session)) {
            try await group.endpoint(session.description).execute(
                query: Self.addDocument, variables: AgentsGraphMutationTests.input(Self.input(notify: stated)),
                operationName: nil, viewer: nil)
        }
        let notify = Self.notify(in: fixture)
        await fixture.tearDown()

        #expect(try GraphQLReply(text).codes.isEmpty, "\(text)")
        #expect(notify == (stated ?? session), "\(text)")
    }

    @Test("the direct endpoint as a model: notify is the session of the model, and a stated notify wins",
          arguments: [false, true])
    func directDoorGivesTheSessionOfTheModel(isStated: Bool) async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let session = ULID()
        let stated = isStated ? ULID() : nil

        let reply = try await ToolContext.$current.withValue(.testModelCall(in: session)) {
            try await fixture.run(
                Self.addDocument, variables: AgentsGraphMutationTests.input(Self.input(notify: stated)), viewer: nil)
        }
        let notify = Self.notify(in: fixture)
        await fixture.tearDown()

        #expect(reply.codes.isEmpty, "\(reply.text)" as Comment)
        #expect(notify == (stated ?? session), "\(reply.text)" as Comment)
    }

    @Test("a person's call, with a viewer and no ToolContext, gets no notify")
    func personGetsNoNotify() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.run(
            Self.addDocument, variables: AgentsGraphMutationTests.input(Self.input(notify: nil)), viewer: .testPerson)
        let notify = Self.notify(in: fixture)
        await fixture.tearDown()

        #expect(reply.codes.isEmpty, "\(reply.text)" as Comment)
        #expect(notify == nil)
    }
}
