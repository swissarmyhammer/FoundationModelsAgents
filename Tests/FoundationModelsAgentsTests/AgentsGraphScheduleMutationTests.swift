import Foundation
import FoundationModelsExtras
import GraphQL
import Testing
import ULID

@testable import FoundationModelsAgents

/// The schedule mutations of the `agents` endpoint (D251): `addSchedule`,
/// `updateSchedule` and `removeSchedule`.
@Suite("Agents graph schedule mutations")
struct AgentsGraphScheduleMutationTests {
    /// One mutation with one `input`.
    private enum Mutation: String, CaseIterable {
        case add, update, remove

        /// The document of the mutation.
        var document: String {
            let name = rawValue.prefix(1).uppercased() + rawValue.dropFirst()
            let selection = self == .remove
                ? "{ id schedule \(ScheduleGraphFixture.scheduleFields) }" : ScheduleGraphFixture.scheduleFields
            return "mutation($input: \(name)ScheduleInput!) { \(field)(input: $input) \(selection) }"
        }

        /// The name of the field.
        var field: String {
            "\(rawValue)Schedule"
        }
    }

    /// The code of an input that is not valid.
    private static let invalidCode = "INVALID_SCHEDULE"

    /// The code of an id that names nothing.
    private static let notFoundCode = "NOT_FOUND"

    /// The code of a mutation of an external client.
    private static let externalCode = "EXTERNAL_CLIENT_READ_ONLY"

    /// Sends one mutation.
    ///
    /// - Parameters:
    ///   - mutation: The mutation.
    ///   - input: The fields of its input.
    ///   - fixture: The fixture.
    ///   - viewer: The client, or `nil` for the agent.
    /// - Returns: The response.
    private static func send(
        _ mutation: Mutation, _ input: [String: Map], to fixture: ScheduleGraphFixture, viewer: GraphQLViewer? = nil
    ) async throws -> GraphQLReply {
        try await fixture.run(
            mutation.document, variables: AgentsGraphMutationTests.input(input), viewer: viewer)
    }

    /// The input of a valid new schedule.
    ///
    /// - Parameters:
    ///   - session: The session that owns it.
    ///   - changes: The fields that replace or add to the valid fields.
    /// - Returns: The fields.
    private static func newSchedule(of session: ULID, _ changes: [String: Map] = [:]) -> [String: Map] {
        let valid: [String: Map] = [
            "sessionId": .string(session.description), "schedule": .string("every 10 minutes"),
            "prompt": .string(ScheduleGraphFixture.prompt), "agent": .string(ScheduleGraphFixture.agent)
        ]
        return valid.merging(changes) { _, change in change }
    }

    // MARK: - addSchedule

    @Test("addSchedule adds a schedule of the session, and gives one change")
    func add() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let session = ULID()
        let cursor = try await fixture.cursor()

        let reply = try await Self.send(
            .add, Self.newSchedule(of: session, ["title": .string("tidy"), "count": 3, "timeZone": .string("UTC")]),
            to: fixture)

        let schedule = try reply.object(Mutation.add.field)
        let task = try #require(await fixture.runner.scheduledTasks(owner: session).first)
        #expect(schedule["id"] as? String == task.id.description)
        #expect(schedule["sessionId"] as? String == session.description)
        #expect(schedule["title"] as? String == "tidy")
        #expect(schedule["count"] as? Int == 3)
        #expect(schedule["state"] as? String == "ACTIVE")
        #expect(task.spec == .interval(seconds: 600))
        #expect(try await fixture.firstEvent(after: cursor).ids == ChangedIDs(added: [task.id.description]))
    }

    @Test("addSchedule uses the runner that knows the session, and gives NOT_FOUND when no one of several does")
    func addSelectsTheRunner() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let second = fixture.makeRunner()
        let session = ULID()
        _ = await fixture.schedule(on: second, owner: session)

        let known = try await Self.send(.add, Self.newSchedule(of: session), to: fixture)
        let unknown = try await Self.send(.add, Self.newSchedule(of: ULID()), to: fixture)

        #expect(known.codes.isEmpty, "\(known.text)")
        #expect(await second.scheduledTasks(owner: session).count == 2)
        #expect(unknown.codes == [Self.notFoundCode])
        #expect(await fixture.runner.scheduler.allTasks().isEmpty)
        await second.stop()
    }

    @Test("addSchedule refuses what schedule agent refuses, and adds nothing")
    func addRefusals() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let changes: [[String: Map]] = [
            ["schedule": .string("every 30 seconds")],
            ["schedule": .string("weekdays at 9")],
            ["prompt": .string("  ")],
            ["agent": .string("no-such-agent")],
            ["count": 0],
            ["timeZone": .string("Mars/Base")],
            ["until": .string("2001-01-01T00:00:00Z")]
        ]

        for change in changes {
            let reply = try await Self.send(.add, Self.newSchedule(of: ULID(), change), to: fixture)
            #expect(reply.codes == [Self.invalidCode], "\(change) gave: \(reply.text)")
        }

        #expect(await fixture.runner.scheduler.allTasks().isEmpty)
    }

    // MARK: - updateSchedule

    @Test("updateSchedule changes the given fields as one change")
    func update() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: ULID(), name: "tidy")
        let cursor = try await fixture.cursor()

        let reply = try await Self.send(
            .update,
            [
                "id": .string(task.id.description), "schedule": .string("0 9 * * *"), "timeZone": .string("UTC"),
                "prompt": .string("a new task"), "enabled": .bool(false)
            ],
            to: fixture)

        let schedule = try reply.object(Mutation.update.field)
        let event = try await fixture.firstEvent(after: cursor)
        #expect(schedule["schedule"] as? String == "0 9 * * *")
        #expect(schedule["prompt"] as? String == "a new task")
        #expect(schedule["title"] as? String == "tidy")
        #expect(schedule["agent"] as? String == ScheduleGraphFixture.agent)
        #expect(schedule["state"] as? String == "PAUSED")
        #expect(event.ids == ChangedIDs(changed: [task.id.description]))
        #expect(try await fixture.cursor() == event.cursor)
    }

    @Test("enabled pauses and resumes a schedule, and the same value again gives no change")
    func pauseAndResume() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)
        let id = Map.string(task.id.description)

        let paused = try await Self.send(.update, ["id": id, "enabled": .bool(false)], to: fixture)
        fixture.clock.advance(by: 3 * ScheduleGraphFixture.interval)
        let resumed = try await Self.send(.update, ["id": id, "enabled": .bool(true)], to: fixture)
        let cursor = try await fixture.cursor()
        _ = try await Self.send(.update, ["id": id, "enabled": .bool(true)], to: fixture)

        #expect(try paused.object(Mutation.update.field)["enabled"] as? Bool == false)
        #expect(try resumed.object(Mutation.update.field)["enabled"] as? Bool == true)
        let after = try #require(await fixture.runner.scheduledTask(id: task.id))
        #expect(after.nextFiring == ScheduleGraphFixture.start.addingTimeInterval(4 * ScheduleGraphFixture.interval))
        #expect(try await fixture.cursor() == cursor)
    }

    @Test("a change to one time clears the end and the count, and a change back gives the default end")
    func limitsFollowTheSchedule() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil, count: 3)
        let id = Map.string(task.id.description)
        let once = DateTime(ScheduleGraphFixture.start.addingTimeInterval(ScheduleGraphFixture.interval)).rfc3339

        let single = try await Self.send(.update, ["id": id, "schedule": .string(once)], to: fixture)
        let recurring = try await Self.send(.update, ["id": id, "schedule": .string("every 1 hour")], to: fixture)

        #expect(try single.object(Mutation.update.field)["count"] is NSNull)
        #expect(try single.object(Mutation.update.field)["until"] is NSNull)
        #expect(try recurring.object(Mutation.update.field)["until"] is String)
        let after = try #require(await fixture.runner.scheduledTask(id: task.id))
        #expect(after.end == ScheduleGraphFixture.start.addingTimeInterval(AgentScheduledTask.defaultLifetime))
    }

    @Test("updateSchedule refuses an ended schedule and an invalid field")
    func updateRefusals() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let active = await fixture.schedule(owner: nil)
        let ended = await fixture.schedule(owner: nil)
        await fixture.runner.cancelSchedule(id: ended.id)

        let endedReply = try await Self.send(
            .update, ["id": .string(ended.id.description), "enabled": .bool(true)], to: fixture)
        let invalidReply = try await Self.send(
            .update, ["id": .string(active.id.description), "agent": .string("no-such-agent")], to: fixture)

        #expect(endedReply.codes == [Self.invalidCode])
        #expect(invalidReply.codes == [Self.invalidCode])
        #expect(await fixture.runner.scheduledTask(id: active.id) == active)
    }

    // MARK: - removeSchedule

    @Test("removeSchedule ends a schedule, which stays with the state ENDED")
    func remove() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)
        let cursor = try await fixture.cursor()

        let reply = try await Self.send(.remove, ["id": .string(task.id.description)], to: fixture)

        let payload = try reply.object(Mutation.remove.field)
        #expect(payload["id"] as? String == task.id.description)
        #expect((payload["schedule"] as? [String: Any])?["state"] as? String == "ENDED")
        #expect(try await fixture.schedule(id: task.id)["state"] as? String == "ENDED")
        #expect(try await fixture.firstEvent(after: cursor).ids == ChangedIDs(changed: [task.id.description]))
    }

    // MARK: - Refusals of each mutation

    @Test("updateSchedule and removeSchedule of an unknown id give NOT_FOUND", arguments: [ULID().description, "no id"])
    func unknownID(id: String) async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }

        for mutation in [Mutation.update, .remove] {
            let reply = try await Self.send(mutation, ["id": .string(id)], to: fixture)
            #expect(reply.codes == [Self.notFoundCode], "\(reply.text)")
        }
    }

    @Test("each mutation refuses an external client and changes nothing, and a device of the user can write")
    func externalClient() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)
        let external = GraphQLViewer(clientId: "other", trust: .external)
        let device = GraphQLViewer(clientId: "phone", trust: .userDevice)
        let id: [String: Map] = ["id": .string(task.id.description)]
        let cursor = try await fixture.cursor()

        let replies = [
            try await Self.send(.add, Self.newSchedule(of: ULID()), to: fixture, viewer: external),
            try await Self.send(.update, id.merging(["enabled": .bool(false)]) { $1 }, to: fixture, viewer: external),
            try await Self.send(.remove, id, to: fixture, viewer: external)
        ]

        for reply in replies {
            #expect(reply.codes == [Self.externalCode], "\(reply.text)")
        }
        #expect(try await fixture.cursor() == cursor)
        let ofDevice = try await Self.send(.remove, id, to: fixture, viewer: device)
        #expect(ofDevice.codes.isEmpty, "\(ofDevice.text)")
    }

    // MARK: - Aliases

    @Test("the aliases of the mutations and of their fields reach the same schedule")
    func aliases() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let session = ULID()

        let created = try await fixture.run(
            """
            mutation { createSchedule(input: { sessionId: "\(session)", cron: "0 9 * * *", task: "first", \
            agentName: "\(ScheduleGraphFixture.agent)", tz: "UTC" }) { id agent } }
            """)
        let schedule = try created.object("createSchedule")
        let id = try #require(schedule["id"] as? String)
        let edited = try await fixture.run(
            """
            mutation { editSchedule(input: { scheduleId: "\(id)", agentName: "\(ScheduleGraphFixture.agent)", \
            label: "tidy" }) { id title agent } }
            """)
        let deleted = try await fixture.run(
            "mutation { deleteSchedule(input: { name: \"\(id)\" }) { id schedule { state } } }")

        #expect(schedule["agent"] as? String == ScheduleGraphFixture.agent)
        #expect(try edited.object("editSchedule")["id"] as? String == id, "\(edited.text)")
        #expect(try edited.object("editSchedule")["title"] as? String == "tidy")
        #expect(try deleted.object("deleteSchedule")["id"] as? String == id, "\(deleted.text)")
    }
}
