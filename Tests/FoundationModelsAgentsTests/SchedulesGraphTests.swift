import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsSkills
import GraphQL
import Testing

/// Pins the queries of the `schedules` endpoint: `schedules`, `schedule(id:)`,
/// `searchSchedules` and `diagnostics`, with the state of the scheduler of
/// this Mac in each item, and the contract of the endpoint.
@Suite("Schedules graph")
struct SchedulesGraphTests {
    /// The name of the golden file of the schema, under `Tests/Fixtures`.
    private static let goldenFileName = "schedules.graphql"

    /// The folder of the golden files, relative to the package root.
    private static let goldenFolder = "Tests/Fixtures"

    /// The lines of a schedule of this Mac with a title and a tag.
    private static let titledLines = SchedulesToolHarness.ownLines + ["title: Morning report", "tags: [ops]"]

    /// The lines of a schedule of another Mac.
    private static let otherLines = [ScheduleFixture.scheduleLine, "machine: other-mac-hash"]

    // MARK: - The contract

    @Test("the endpoint is schedules, version 1, of the server")
    func theEndpointNamesItself() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        #expect(fixture.graph.name == "schedules")
        #expect(fixture.graph.version == "1")
        #expect(fixture.graph.scope == .server)
        await fixture.tearDown()
    }

    @Test("each type, field, argument and enum value of the schema has a description")
    func eachPartHasADescription() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let undescribed = try GraphQLSchemaDescriptions.undescribed(in: buildSchema(source: fixture.graph.schema))

        #expect(undescribed.isEmpty)
        await fixture.tearDown()
    }

    @Test("the SDL schema is the schema in the golden file")
    func theSchemaMatchesTheGoldenFile() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let goldenFile = PackageRoot.directory.appendingPathComponent(Self.goldenFolder)
            .appendingPathComponent(Self.goldenFileName)

        #expect(GraphQLSchemaGolden.problems(of: fixture.graph.schema, against: goldenFile).isEmpty)
        await fixture.tearDown()
    }

    // MARK: - schedules and schedule

    @Test("schedules gives each schedule with its state on this Mac and the name of this Mac")
    func schedulesGivesTheState() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let reply = try await fixture.run("{ schedules { items { id state machine } nextCursor } }")
        let items = try reply.pageItems("schedules")

        #expect(items.map { $0["id"] as? String } == [ScheduleFixture.id], "\(reply.text)")
        #expect(items.first?["state"] as? String == "ACTIVE")
        #expect(items.first?["machine"] as? String == "on \(SchedulesToolHarness.machineName) (this Mac)")
        await fixture.tearDown()
    }

    @Test("schedule gives the fields of the file and the counts of this Mac")
    func scheduleGivesTheFields() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: Self.titledLines)

        let schedule = try await fixture.schedule().object("schedule")

        #expect(schedule["title"] as? String == "Morning report")
        #expect(schedule["schedule"] as? String == ScheduleFixture.cron)
        #expect(schedule["timeZone"] as? String == TimeZone(identifier: "UTC")?.identifier)
        #expect(schedule["agent"] as? String == AgentCatalog.defaultAgentID)
        #expect(schedule["prompt"] as? String == ScheduleFixture.prompt)
        #expect(schedule["tags"] as? [String] == ["ops"])
        #expect(schedule["enabled"] as? Bool == true)
        #expect((schedule["layer"] as? [String: Any])?["name"] as? String == "USER")
        #expect(schedule["runCount"] as? Int == 0)
        #expect(schedule["nextFiring"] is String)
        #expect(schedule["trashID"] is NSNull)
        await fixture.tearDown()
    }

    @Test("a schedule of another Mac has the state OTHER_MACHINE and never the id of a Mac")
    func otherMacHasItsState() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: Self.otherLines)

        let reply = try await fixture.schedule()
        let schedule = try reply.object("schedule")

        #expect(schedule["state"] as? String == "OTHER_MACHINE", "\(reply.text)")
        #expect(!reply.text.contains("other-mac-hash"))
        await fixture.tearDown()
    }

    @Test("the machine of a schedule of another Mac is on another Mac, with no hint for a model")
    func otherMacMachineIsPlain() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: Self.otherLines)

        let reply = try await fixture.schedule()

        #expect(try reply.object("schedule")["machine"] as? String == "on another Mac", "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("an id that no schedule has gives null")
    func unknownIDGivesNull() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.schedule("nobody")

        #expect(reply.codes.isEmpty)
        #expect(reply.isNull("schedule"))
        await fixture.tearDown()
    }

    @Test("a schedule file that did not load is no item, and diagnostics names it")
    func failedFileIsADiagnostic() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: ["title: no schedule key"])

        let reply = try await fixture.run(
            "{ schedules { items { id } } diagnostics { items { id code severity message } } }")
        let diagnostics = try reply.pageItems("diagnostics")

        #expect(try reply.pageItems("schedules").isEmpty, "\(reply.text)")
        #expect(diagnostics.contains { $0["id"] as? String == ScheduleFixture.id && $0["severity"] as? String == "ERROR" })
        await fixture.tearDown()
    }

    @Test("schedules with is:trashed gives the copy in the Trash, with its trash id and time")
    func trashedCopyIsInTheTrashList() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: Self.titledLines)
        _ = try await fixture.harness.perform("trash schedule", ["id": ScheduleFixture.id])

        let reply = try await fixture.run(
            #"{ schedules(filter: "is:trashed") { items { id title trashID trashedAt state } } }"#)
        let copy = try #require(try reply.pageItems("schedules").first, "\(reply.text)")

        #expect(copy["id"] as? String == ScheduleFixture.id)
        #expect(copy["title"] as? String == "Morning report")
        #expect(copy["trashID"] is String)
        #expect(copy["trashedAt"] is String)
        #expect(copy["state"] is NSNull)
        await fixture.tearDown()
    }

    @Test("searchSchedules finds a schedule by a word of its title, and findSchedules is its alias")
    func searchFindsByTitle() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: Self.titledLines)

        let reply = try await fixture.run(#"{ findSchedules(query: "morning") { items { id } nextCursor } }"#)

        #expect(try reply.pageItems("findSchedules").map { $0["id"] as? String } == [ScheduleFixture.id], "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("a search page gives one row of the noun schedule for each item, with the title and the total")
    func aSearchPageGivesTheRows() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: Self.titledLines)

        let reply = try await fixture.run(
            #"{ searchSchedules(query: "morning") { items { id } rows { id noun title matchedKeys } total } }"#)
        let page = try reply.object("searchSchedules")
        let rows = try #require(page["rows"] as? [[String: Any]], "\(reply.text)")

        #expect(try reply.pageItems("searchSchedules").map { $0["id"] as? String } == [ScheduleFixture.id])
        #expect(rows.map { [$0["id"] as? String, $0["noun"] as? String, $0["title"] as? String] }
            == [[ScheduleFixture.id, SchedulesAliases.schedule.singular, "Morning report"]], "\(reply.text)")
        #expect(rows.allSatisfy { ($0["matchedKeys"] as? [String])?.contains(SearchMetadata.Key.name) == true })
        #expect(page["total"] as? Int == 1, "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("the filter of searchSchedules keeps only the matches that pass it", arguments: [("#ops", 1), ("#other", 0)])
    func theFilterOfTheSearchIsATest(filter: String, count: Int) async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: Self.titledLines)

        let reply = try await fixture.run(
            "{ searchSchedules(query: \"morning\", filter: \"\(filter)\") { items { id } } }")

        #expect(try reply.pageItems("searchSchedules").count == count, "\(reply.text)")
        await fixture.tearDown()
    }

    @Test("a query before the first load of the registry gives CATALOG_NOT_LOADED")
    func queryBeforeTheLoadIsRefused() async throws {
        let layer = try TemporaryLayer.make(holding: [:])
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.userLayer])
        let runner = ScheduleRunner(
            registry: registry, machine: SchedulesToolHarness.machine, machineName: SchedulesToolHarness.machineName,
            store: InMemoryScheduleStateStore(records: []), starter: RecordingFiringStarter(),
            clock: ManualScheduleClock(start: SchedulesToolHarness.start))
        let graph = try SchedulesGraph(runner: runner, machineName: SchedulesToolHarness.machineName)

        let reply = try GraphQLReply(
            await graph.execute(query: "{ schedules { items { id } } }", variables: [:], operationName: nil, viewer: nil))

        #expect(reply.codes == ["CATALOG_NOT_LOADED"])
    }

    @Test("schedules passes the page check of Extras")
    func theSchedulesPassThePageCheck() async throws {
        let files = Dictionary(
            uniqueKeysWithValues: (1...GraphQLPageConformance.itemCount).map { number in
                (ScheduleFixture.documentPath(of: "s\(number)"), ScheduleFixture.text(SchedulesToolHarness.ownLines))
            })
        let fixture = try await SchedulesGraphFixture.make(files)

        let problems = await GraphQLPageConformance.problems(
            ofList: "schedules", on: fixture.graph, otherValues: ["filter": #""other""#],
            otherLists: ["searchSchedules": #"query: "other""#])

        #expect(problems == [])
        await fixture.tearDown()
    }
}
