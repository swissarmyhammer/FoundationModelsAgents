import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Pins the change feed of the `schedules` endpoint: `cursor` and
/// `changes(after:)`, fed from the changes of the scheduler and the reloads
/// of the registry, and the contract of the endpoint.
///
/// No test waits on a time. A mutation returns after its change is in the
/// change log, and each call makes a step of the feed before it reads the
/// cursor, thus the events through a cursor are in the buffer of the log
/// when a subscription starts. A firing of the clock is the one change that
/// comes later: the test waits for its event, and the manual clock moves only
/// when the test moves it.
@Suite("Schedules graph changes")
struct SchedulesGraphChangesTests {
    /// The id input of the schedule of the fixture.
    private static let idInput: [String: Map] = ["id": .string(ScheduleFixture.id)]

    /// The seconds from the start of the clock to the first firing of the
    /// schedule of the fixture: 08:00 to 09:00 UTC.
    private static let secondsToTheFiring: TimeInterval = 3600

    /// The open problems of the endpoint check that are work of other cards:
    /// the form of the `input` of `emptyTrash` (``KnownProblem/Card/trash``).
    private static let knownEndpointProblems = [
        KnownProblem(
            text: "rule 7: The mutation emptyTrash(input: EmptyTrashInput) is not of the form "
                + "emptyTrash(input: EmptyTrashInput!).",
            card: KnownProblem.Card.trash)
    ]

    /// Gives each event after a cursor through the newest change.
    ///
    /// - Parameters:
    ///   - start: The cursor to resume after.
    ///   - fixture: The endpoint.
    /// - Returns: The events, oldest first.
    /// - Throws: The fault of the endpoint, or a failed requirement.
    private static func events(after start: String, of fixture: SchedulesGraphFixture) async throws -> [ChangeEvent] {
        let end = try await ChangeEvent.cursor(of: fixture.graph)
        return try await ChangeEvent.events(after: start, through: end, of: fixture.graph)
    }

    @Test("the endpoint conforms to the rules of EXTRAS-9, with scheduleChanges as an alias of changes")
    func theEndpointConforms() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        let cursor = try await ChangeEvent.cursor(of: fixture.graph)
        _ = try await fixture.mutate("updateSchedule", Self.idInput.merging(["title": .string("New")]) { $1 })
        let changesProbe = GraphQLAliasProbe(
            query: "subscription($after: String) { scheduleChanges(after: $after) { cursor } }",
            variables: ["after": .string(cursor)], from: "scheduleChanges", to: "changes", kind: .subscription)
        let nameProbe = GraphQLAliasProbe(
            query: "{ schedule(name: \"\(ScheduleFixture.id)\") { id } }", from: "name", to: "id")

        let problems = await GraphQLEndpointConformance.problems(
            of: fixture.graph, scope: .server, probes: [nameProbe, changesProbe], codes: SchedulesGraphError.codes,
            clock: ManualRunClock())

        KnownProblem.expect(problems, known: Self.knownEndpointProblems)
        await fixture.tearDown()
    }

    @Test("a mutation gives one change, in the log when the mutation returns")
    func aMutationGivesOneChange() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        let start = try await ChangeEvent.cursor(of: fixture.graph)

        _ = try await fixture.mutate("updateSchedule", Self.idInput.merging(["title": .string("New")]) { $1 })
        let count = await fixture.graph.storedResponseCount(
            ofSubscription: "subscription { changes(after: \"\(start)\") { cursor } }", variables: [:],
            operationName: nil)
        let events = try await Self.events(after: start, of: fixture)

        #expect(count == 1)
        #expect(events.map(\.ids) == [ChangedIDs(added: [], changed: [ScheduleFixture.id], removed: [])])
        await fixture.tearDown()
    }

    @Test("an add gives added, and a trash gives removed")
    func addAndTrashGiveTheirIDs() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let start = try await ChangeEvent.cursor(of: fixture.graph)
        let add: [String: Map] = [
            "id": .string(ScheduleFixture.id), "schedule": .string(ScheduleFixture.cron),
            "prompt": .string("Review.")
        ]

        _ = try await fixture.mutate("addSchedule", add)
        _ = try await fixture.mutate("trashSchedule", Self.idInput)
        let events = try await Self.events(after: start, of: fixture)

        #expect(
            events.map(\.ids) == [
                ChangedIDs(added: [ScheduleFixture.id], changed: [], removed: []),
                ChangedIDs(added: [], changed: [], removed: [ScheduleFixture.id])
            ])
        await fixture.tearDown()
    }

    @Test("a write of the schedules tool is a change of the endpoint too")
    func aWriteOfTheToolIsAChange() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        let start = try await ChangeEvent.cursor(of: fixture.graph)

        _ = try await fixture.harness.call("pause schedule", ["id": ScheduleFixture.id])
        let events = try await Self.events(after: start, of: fixture)

        #expect(events.map(\.ids) == [ChangedIDs(added: [], changed: [ScheduleFixture.id], removed: [])])
        await fixture.tearDown()
    }

    @Test("a firing on the clock of the scheduler gives a change with the id of the schedule")
    func aFiringGivesAChange() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        let start = try await ChangeEvent.cursor(of: fixture.graph)
        await fixture.harness.clock.waitForSleepers(atLeast: 1)

        fixture.harness.clock.advance(by: Self.secondsToTheFiring)
        let event = try await ChangeEvent.first(after: start, of: fixture.graph)

        #expect(event.ids.changed == [ScheduleFixture.id])
        #expect(fixture.harness.starter.firings == [RecordingFiringStarter.Firing(id: ScheduleFixture.id, number: 1)])
        await fixture.tearDown()
    }

    @Test("a cursor that the log cannot resume after states one stored response")
    func aCursorOfAnotherRunStatesOneStoredResponse() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let count = await fixture.graph.storedResponseCount(
            ofSubscription: "subscription { changes(after: \"another-run:1\") { cursor } }", variables: [:],
            operationName: nil)

        #expect(count == 1)
        await fixture.tearDown()
    }
}
