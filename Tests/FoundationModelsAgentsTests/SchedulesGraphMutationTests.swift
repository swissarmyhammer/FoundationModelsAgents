import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Operations
import Testing

/// Pins the mutations of the `schedules` endpoint: one for each write verb of
/// the `schedules` tool, each with one `input`, each through the same request
/// of the shared context, and the field marks of the endpoint.
@Suite("Schedules graph mutations")
struct SchedulesGraphMutationTests {
    /// The input of a new schedule.
    private static let newInput: [String: Map] = [
        "id": .string(ScheduleFixture.id), "schedule": .string(ScheduleFixture.cron),
        "prompt": .string("Write the report."), "timeZone": .string("UTC")
    ]

    /// The id input of the schedule of the fixture.
    private static let idInput: [String: Map] = ["id": .string(ScheduleFixture.id)]

    /// The selection of a schedule after a write.
    private static let stateSelection = "{ id state enabled machine tags title runCount liveRunId }"

    // MARK: - addSchedule

    @Test("addSchedule writes the SCHEDULE.md of this Mac in the user layer and gives the schedule")
    func addWritesThisMac() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.mutate("addSchedule", Self.newInput, selection: Self.stateSelection)
        let schedule = try reply.object("addSchedule")

        #expect(schedule["state"] as? String == "ACTIVE", "\(reply.text)")
        #expect(try fixture.harness.userText().contains("machine: \(SchedulesToolHarness.machine)"))
        await fixture.tearDown()
    }

    @Test("addSchedule of an id that the layer holds gives SCHEDULE_EXISTS")
    func addOfAnExistingIDIsRefused() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let reply = try await fixture.mutate("addSchedule", Self.newInput)

        #expect(reply.codes == ["SCHEDULE_EXISTS"], "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("addSchedule with a machine that is not this gives INVALID_SCHEDULE and writes nothing")
    func addWithANamedMachineIsRefused() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.mutate(
            "addSchedule", Self.newInput.merging(["machine": .string("Studio")]) { $1 })

        #expect(reply.codes == ["INVALID_SCHEDULE"], "\(reply.text)")
        let file = fixture.harness.user.root.appending(path: ScheduleFixture.documentPath())
        #expect(!FileManager.default.fileExists(atPath: file.path))
        await fixture.tearDown()
    }

    // MARK: - updateSchedule

    @Test("updateSchedule with removing removes the key from the file")
    func updateRemovesAKey() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines + ["title: Old"])

        let reply = try await fixture.mutate(
            "updateSchedule", Self.idInput.merging(["removing": .array([.string("title")])]) { $1 },
            selection: Self.stateSelection)

        #expect(try reply.object("updateSchedule")["title"] is NSNull, "\(reply.text)")
        #expect(try !fixture.harness.userText().contains("title:"))
        await fixture.tearDown()
    }

    @Test("updateSchedule with enabled false pauses the schedule, as disable schedule does")
    func updateWithEnabledFalsePauses() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let reply = try await fixture.mutate(
            "updateSchedule", Self.idInput.merging(["enabled": .bool(false)]) { $1 }, selection: Self.stateSelection)

        #expect(try reply.object("updateSchedule")["state"] as? String == "PAUSED", "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("updateSchedule with addTags and removeTags changes the tags, as tag and untag schedule do")
    func updateChangesTags() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines + ["tags: [old]"])

        let reply = try await fixture.mutate(
            "updateSchedule",
            Self.idInput.merging(["addTags": .array([.string("ops")]), "removeTags": .array([.string("old")])]) { $1 },
            selection: Self.stateSelection)

        #expect(try reply.object("updateSchedule")["tags"] as? [String] == ["ops"], "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("updateSchedule of an id that no schedule has gives NOT_FOUND")
    func updateOfAnUnknownID() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.mutate("updateSchedule", Self.idInput.merging(["title": .string("x")]) { $1 })

        #expect(reply.codes == ["NOT_FOUND"], "\(reply.text)")
        await fixture.tearDown()
    }

    // MARK: - The Trash

    @Test("trashSchedule, restoreSchedule and emptyTrash move the schedule out, back, and delete it")
    func theTrashMutations() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let trashed = try await fixture.mutate("trashSchedule", Self.idInput, selection: "{ id trashID }")
        let restored = try await fixture.mutate("restoreSchedule", Self.idInput, selection: "{ id trashID state }")
        _ = try await fixture.mutate("trashSchedule", Self.idInput, selection: "{ id }")
        let emptied = try await fixture.run("mutation { emptyTrash(input: {}) { count ids } }")

        #expect(try trashed.object("trashSchedule")["trashID"] is String, "\(trashed.text)")
        #expect(try restored.object("restoreSchedule")["state"] as? String == "ACTIVE", "\(restored.text)")
        #expect(try emptied.object("emptyTrash")["ids"] as? [String] == [ScheduleFixture.id], "\(emptied.text)")
        await fixture.tearDown()
    }

    @Test("the input of emptyTrash has the type EmptyTrashSchedulesInput")
    func emptyTrashInputTypeNamesTheNoun() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        _ = try await fixture.mutate("trashSchedule", Self.idInput, selection: "{ id }")

        let emptied = try await fixture.run(
            "mutation($input: EmptyTrashSchedulesInput!) { emptyTrash(input: $input) { count } }",
            variables: ["input": .dictionary([:])])

        #expect(try emptied.object("emptyTrash")["count"] as? Int == 1, "\(emptied.text)")
        await fixture.tearDown()
    }

    // MARK: - startSchedule

    @Test("startSchedule fires a schedule of this Mac now, one time, and runSchedule is its alias")
    func startFiresNow() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let reply = try await fixture.run(
            #"mutation { runSchedule(input: { id: "\#(ScheduleFixture.id)" }) { runCount liveRunId } }"#)

        #expect(fixture.harness.starter.firings == [RecordingFiringStarter.Firing(id: ScheduleFixture.id, number: 1)])
        #expect(try reply.object("runSchedule")["runCount"] as? Int == 1, "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("startSchedule of a schedule of another Mac starts nothing, and gives INVALID_SCHEDULE")
    func startOfAnotherMac() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: [ScheduleFixture.scheduleLine, "machine: other"])

        let reply = try await fixture.mutate("startSchedule", Self.idInput)

        #expect(reply.codes == ["INVALID_SCHEDULE"], "\(reply.text)")
        #expect(fixture.harness.starter.firings.isEmpty)
        await fixture.tearDown()
    }

    // MARK: - Access and marks

    @Test("a client starts a schedule through the gate, as the agent does")
    func aClientCanStartASchedule() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        let document = "mutation($input: StartScheduleInput!) { startSchedule(input: $input) { id } }"
        let viewer = GraphQLViewer(clientId: "phone")

        let denial = await GraphQLGate.check(
            query: document, variables: AgentsGraphMutationTests.input(Self.idInput), operationName: nil,
            endpoint: fixture.graph, viewer: viewer, checks: [])
        let reply = try await fixture.run(
            document, variables: AgentsGraphMutationTests.input(Self.idInput), viewer: viewer)

        #expect(denial == nil)
        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(fixture.harness.starter.firings == [RecordingFiringStarter.Firing(id: ScheduleFixture.id, number: 1)])
        await fixture.tearDown()
    }

    /// The problem of the argument `filter` of `searchSchedules`, which the
    /// operation `search schedules` of the tool does not have yet: the tool
    /// side is the work of step 5 (``KnownProblem/Card/toolSurface``).
    static let searchFilterProblem =
        "The argument filter of Query.searchSchedules has no parameter of the same name in search schedules."

    @Test("the field marks name the operation of the tool of each root field, and startSchedule delegates")
    func theFieldMarksConform() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let exceptions = SchedulesGraph.operationsInUpdate.map { op in
            GraphQLOperationException.operation(op, reason: "updateSchedule does its work.")
        }

        let problems = GraphQLCatalogConformance.operationFieldProblems(
            tool: fixture.harness.tool.operationTool, endpoint: fixture.graph,
            oneSided: SchedulesGraph.endpointOnlyNames, exceptions: exceptions)

        KnownProblem.expect(
            problems, known: [KnownProblem(text: Self.searchFilterProblem, card: KnownProblem.Card.toolSurface)])
        #expect(fixture.graph.fieldMarks["Mutation.startSchedule"]?.operation?.facts == [.delegate])
        await fixture.tearDown()
    }

    @Test("scheduleCursor is the cursor, and scheduleChanges is the subscription of the changes")
    func theChangeFeedAliases() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.run("{ scheduleCursor }")
        let count = await fixture.graph.storedResponseCount(
            ofSubscription: "subscription { scheduleChanges { cursor } }", variables: [:], operationName: nil)

        #expect(reply.data?["scheduleCursor"] is String, "\(reply.text)")
        #expect(count == 0)
        await fixture.tearDown()
    }
}
