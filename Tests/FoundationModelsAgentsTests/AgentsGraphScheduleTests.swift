import Foundation
import FoundationModelsExtras
import GraphQL
import Testing
import ULID

@testable import FoundationModelsAgents

/// The reads of the schedules of the `agents` endpoint (D251): `schedules`,
/// `schedule(id:)`, `scheduleCursor` and `scheduleChanges(after:)`.
///
/// A change of a schedule returns after it is in the change log, thus a test
/// reads the change with no wait: the subscription replays the buffered
/// changes after the cursor at once.
@Suite("Agents graph schedules")
struct AgentsGraphScheduleTests {
    /// The code of a cursor that the endpoint cannot resume after.
    private static let resyncCode = "RESYNC_REQUIRED"

    /// A cursor that no change log made.
    private static let foreignCursor = "no-such-epoch:1"

    /// The query of the ids of the first page of the schedules.
    private static let idsQuery = "{ schedules { items { id } } }"

    /// Reads the ids of the schedules of the page of a response.
    ///
    /// - Parameters:
    ///   - reply: The response.
    ///   - key: The response key of the page.
    /// - Returns: The ids, in order.
    /// - Throws: A failed requirement when the response has no page.
    private static func ids(in reply: GraphQLReply, at key: String = "schedules") throws -> [String] {
        try reply.pageItems(key).compactMap { $0["id"] as? String }
    }

    // MARK: - Queries

    @Test("schedules gives the tasks of each runner of the registry, oldest first, and sessionId selects one session")
    func schedulesOfEachRunner() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let second = fixture.makeRunner()
        let session = ULID()
        let other = ULID()
        let tasks = [
            await fixture.schedule(owner: session),
            await fixture.schedule(on: second, owner: other),
            await fixture.schedule(owner: nil),
        ]
        let sessionQuery = "query($session: ID) { schedules(sessionId: $session) { items { id sessionId } } }"

        let all = try await fixture.run(Self.idsQuery)
        let one = try await fixture.run(sessionQuery, variables: ["session": .string(other.description)])
        let none = try await fixture.run(sessionQuery, variables: ["session": .string(ULID().description)])
        let invalid = try await fixture.run(sessionQuery, variables: ["session": .string("no session")])

        #expect(try Self.ids(in: all) == tasks.map(\.id.description).sorted())
        #expect(try Self.ids(in: one) == [tasks[1].id.description])
        #expect(try one.pageItems("schedules").first?["sessionId"] as? String == other.description)
        #expect(try Self.ids(in: none).isEmpty)
        #expect(try Self.ids(in: invalid).isEmpty)
        await second.stop()
    }

    @Test("schedule(id:) gives the fields that show schedule gives")
    func fieldsOfASchedule() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let session = ULID()
        let task = await fixture.schedule(owner: session, count: 2, name: "tidy")

        let schedule = try await fixture.schedule(id: task.id)

        #expect(schedule["id"] as? String == task.id.description)
        #expect(schedule["sessionId"] as? String == session.description)
        #expect(schedule["title"] as? String == "tidy")
        #expect(schedule["agent"] as? String == ScheduleGraphFixture.agent)
        #expect(schedule["prompt"] as? String == ScheduleGraphFixture.prompt)
        #expect(schedule["schedule"] as? String == task.schedule)
        #expect(schedule["timeZone"] as? String == task.timeZoneIdentifier)
        #expect(schedule["until"] is NSNull)
        #expect(schedule["count"] as? Int == 2)
        #expect(schedule["enabled"] as? Bool == true)
        #expect(schedule["state"] as? String == "ACTIVE")
        #expect(schedule["endReason"] is NSNull)
        #expect(schedule["nextFiring"] is String)
        #expect(schedule["runCount"] as? Int == 0)
        #expect(schedule["skippedCount"] as? Int == 0)
        #expect(schedule["missedCount"] as? Int == 0)
        #expect(schedule["lastResult"] is NSNull)
    }

    @Test("a paused and an ended schedule give their state")
    func statesOfASchedule() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)

        await fixture.runner.pauseSchedule(id: task.id)
        let paused = try await fixture.schedule(id: task.id)
        await fixture.runner.cancelSchedule(id: task.id)
        let ended = try await fixture.schedule(id: task.id)

        #expect(paused["state"] as? String == "PAUSED")
        #expect(paused["enabled"] as? Bool == false)
        #expect(paused["sessionId"] is NSNull)
        #expect(ended["state"] as? String == "ENDED")
        #expect(ended["endReason"] is String)
        #expect(ended["nextFiring"] is NSNull)
    }

    @Test("an id that no schedule has gives null", arguments: [ULID().description, "no id"])
    func unknownID(id: String) async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }

        let reply = try await fixture.run(ScheduleGraphFixture.scheduleQuery, variables: ["id": .string(id)])

        #expect(reply.codes.isEmpty)
        #expect(reply.isNull("schedule"))
    }

    // MARK: - Changes

    @Test("an add, a pause, a resume and an end give one change each")
    func oneChangeForEachStep() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        let task = await fixture.schedule(owner: nil)
        let added = try await fixture.firstEvent(after: start)
        await fixture.runner.pauseSchedule(id: task.id)
        let paused = try await fixture.firstEvent(after: added.cursor)
        await fixture.runner.resumeSchedule(id: task.id)
        let resumed = try await fixture.firstEvent(after: paused.cursor)
        await fixture.runner.cancelSchedule(id: task.id)
        let ended = try await fixture.firstEvent(after: resumed.cursor)

        #expect(added.ids == ChangedIDs(added: [task.id.description]))
        for event in [paused, resumed, ended] {
            #expect(event.ids == ChangedIDs(changed: [task.id.description]))
        }
        #expect(try await fixture.cursor() == ended.cursor, "each step gives one change and no more")
    }

    @Test("a step that changes nothing gives no change")
    func noChangeForNoStep() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)
        let cursor = try await fixture.cursor()

        await fixture.runner.resumeSchedule(id: task.id)
        await fixture.runner.pauseSchedule(id: ULID())

        #expect(try await fixture.cursor() == cursor)
    }

    /// The firing and its result are two changes. The run can end before or
    /// after the firing is recorded, thus the test reads the two.
    ///
    /// The tick returns after the change of the firing is in the log. The run
    /// of the firing puts the change of its result in the log before it gives
    /// its final state. Thus after that final state the test reads the cursor,
    /// and reads the two changes from the buffer of the log with no wait.
    @Test("a firing and its result give a change each, and the schedule has the last result")
    func changesOfAFiring() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let owner = ULID()
        let task = await fixture.schedule(owner: owner)
        let start = try await fixture.cursor()
        fixture.clock.advance(by: ScheduleGraphFixture.interval)
        await fixture.runner.scheduler.tick()
        _ = try await NestedRunTests.onlyRun(of: fixture.runner, caller: owner).finalState()

        let events = try await fixture.events(after: start, through: fixture.cursor())
        let schedule = try await fixture.schedule(id: task.id)

        #expect(events.map(\.ids) == [ChangedIDs](repeating: ChangedIDs(changed: [task.id.description]), count: 2))
        #expect(schedule["runCount"] as? Int == 1)
        #expect((schedule["lastResult"] as? String)?.contains(ScheduleGraphFixture.report) == true)
    }

    @Test("the close of a session removes its schedules, and one change names them")
    func closeOfASession() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let session = ULID()
        let tasks = [await fixture.schedule(owner: session), await fixture.schedule(owner: session)]
        let cursor = try await fixture.cursor()

        await fixture.runner.cancelRuns(caller: session)
        let event = try await fixture.firstEvent(after: cursor)
        let left = try await fixture.run(Self.idsQuery)

        #expect(event.ids == ChangedIDs(removed: tasks.map(\.id.description).sorted()))
        #expect(try Self.ids(in: left).isEmpty)
    }

    @Test("the stop of a runner removes its schedules, and a restore on a new runner adds them again")
    func stopAndRestore() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let store = AgentScheduleStoreTests.MemoryScheduleStore()
        let session = ULID()
        await fixture.runner.useScheduleStore(store)
        let id = await fixture.schedule(owner: session).id.description
        let start = try await fixture.cursor()

        await fixture.runner.stop()
        let removed = try await fixture.firstEvent(after: start)
        let afterStop = try await fixture.run(Self.idsQuery)
        let next = fixture.makeRunner()
        await next.useScheduleStore(store)
        _ = try await next.restoreSchedules(of: session)
        let restored = try await fixture.firstEvent(after: removed.cursor)
        let afterRestore = try await fixture.run(Self.idsQuery)

        #expect(removed.ids == ChangedIDs(removed: [id]))
        #expect(try Self.ids(in: afterStop).isEmpty)
        #expect(restored.ids == ChangedIDs(added: [id]))
        #expect(try Self.ids(in: afterRestore) == [id])
        await next.stop()
    }

    /// The release queues the change of the removal in the change feed of the
    /// registry, and no call waits for it. The feed puts the changes in the
    /// log in queue order. Thus the test adds a task on the first runner after
    /// the release: that call returns when its change is in the log, and the
    /// removal is then in the log before it. The test reads the two changes
    /// from the buffer of the log with no wait.
    @Test("the release of a runner with no stop removes its schedules")
    func releaseOfARunner() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        var second: AgentRunner? = fixture.makeRunner()
        let task = await fixture.schedule(on: second, owner: nil)
        let cursor = try await fixture.cursor()
        weak var released: AgentRunner?
        weak var releasedScheduler: AgentScheduler?
        released = second
        releasedScheduler = await second?.scheduler

        second = nil
        try #require(releasedScheduler == nil, "the release did not end the scheduler, thus it queued no removal")
        let later = await fixture.schedule(owner: nil)
        let end = try await fixture.cursor()
        let events = try await fixture.events(after: cursor, through: end)
        let left = try await fixture.run(Self.idsQuery)

        #expect(released == nil)
        #expect(
            events.map(\.ids) == [
                ChangedIDs(removed: [task.id.description]), ChangedIDs(added: [later.id.description]),
            ])
        #expect(try Self.ids(in: left) == [later.id.description])
    }

    @Test("a change of a schedule does not move the cursor of the agents")
    func separateChangeLogs() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let agents = try await ChangeEvent.cursor(of: fixture.graph)

        _ = await fixture.schedule(owner: nil)

        #expect(try await ChangeEvent.cursor(of: fixture.graph) == agents)
    }

    @Test("a cursor that cannot resume gives RESYNC_REQUIRED")
    func resyncRequired() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }

        var responses = try await fixture.graph.subscribe(
            query: "subscription { scheduleChanges(after: \"\(Self.foreignCursor)\") { cursor } }", variables: [:],
            operationName: nil, viewer: nil
        ).makeAsyncIterator()
        let reply = try GraphQLReply(try #require(try await responses.next()))

        #expect(reply.codes == [Self.resyncCode])
    }

    // MARK: - Aliases

    @Test("listSchedules and allSchedules name schedules", arguments: ["listSchedules", "allSchedules"])
    func aliasesOfSchedules(alias: String) async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)

        let reply = try await fixture.run("{ \(alias) { items { id } } }")

        #expect(try Self.ids(in: reply, at: alias) == [task.id.description])
        #expect(reply.rewrites.contains { $0.from == alias && $0.to == "schedules" })
    }

    @Test("getSchedule and showSchedule name schedule", arguments: ["getSchedule", "showSchedule"])
    func aliasesOfSchedule(alias: String) async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)

        let reply = try await fixture.run("{ \(alias)(id: \"\(task.id)\") { id } }")

        #expect(try reply.object(alias)["id"] as? String == task.id.description)
    }

    @Test(
        "the aliases of id name id, as in show schedule",
        arguments: ["name", "scheduleName", "scheduleId", "scheduleID", "taskId"])
    func aliasesOfTheID(alias: String) async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let task = await fixture.schedule(owner: nil)

        let reply = try await fixture.run("{ schedule(\(alias): \"\(task.id)\") { id } }")

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("schedule")["id"] as? String == task.id.description)
    }

    @Test("schedulesChanges names scheduleChanges, and since names after")
    func aliasesOfTheChanges() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let cursor = try await fixture.cursor()
        let task = await fixture.schedule(owner: nil)

        var responses = try await fixture.graph.subscribe(
            query: "subscription { schedulesChanges(since: \"\(cursor)\") { \(ChangeEvent.eventFields) } }",
            variables: [:], operationName: nil, viewer: nil
        ).makeAsyncIterator()
        let event = try ChangeEvent(response: try #require(try await responses.next()), at: "schedulesChanges")

        #expect(event.ids == ChangedIDs(added: [task.id.description]))
    }
}
