import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Tests of the group `schedules` of the unified GraphQL namespace (Extras
/// `docs/SHARED-SURFACES.md`, "The unified namespace", parts 3 to 5).
@Suite("The group schedules")
struct SchedulesGroupTests {
    /// The standard fields of the group, with the root field of the endpoint
    /// of each one.
    private static let standardFields = GraphQLCatalogGroup.Fields(
        query: [
            "list": "schedules", "show": "schedule", "search": "searchSchedules", "diagnostics": "diagnostics",
            "cursor": "cursor"
        ],
        mutation: [
            "add": "addSchedule", "update": "updateSchedule", "trash": "trashSchedule",
            "restore": "restoreSchedule", "emptyTrash": "emptyTrash"
        ])

    /// Gives the one group of a tool that has the endpoint of the fixture.
    ///
    /// - Parameter fixture: The fixture of the endpoint.
    /// - Returns: The groups of the tool.
    /// - Throws: The error of the tool.
    private static func groups(of fixture: SchedulesGraphFixture) throws -> [GraphQLCatalogGroup] {
        try fixture.toolWithGroup().graphQLGroups
    }

    @Test("a tool with the endpoint gives one group with the name schedules")
    func name() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let names = try Self.groups(of: fixture).map(\.name)
        await fixture.tearDown()

        #expect(names == ["schedules"])
    }

    @Test("the owner of the group is the package FoundationModelsAgents")
    func owner() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let owners = try Self.groups(of: fixture).map(\.owner)
        await fixture.tearDown()

        #expect(owners == ["FoundationModelsAgents"])
    }

    @Test("a tool with no endpoint gives no group")
    func noEndpoint() async throws {
        let harness = try await SchedulesToolHarness.make()
        let groups = harness.tool.graphQLGroups
        await harness.tearDown()

        #expect(groups.isEmpty)
    }

    @Test("the group has the scope of the endpoint: the server")
    func scope() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let scopes = try Self.groups(of: fixture).map(\.scope)
        await fixture.tearDown()

        #expect(scopes == [.server])
    }

    @Test("the group has the standard fields of the columns of the noun schedule")
    func standardFields() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let fields = try Self.groups(of: fixture).map(\.standardFields)
        await fixture.tearDown()

        #expect(fields == [Self.standardFields])
    }

    @Test("startSchedule is the field start of the group, by its declared verb, and machines keeps its name")
    func extraFields() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let fields = try Self.groups(of: fixture).map(\.extraFields)
        await fixture.tearDown()

        #expect(
            fields == [
                GraphQLCatalogGroup.Fields(query: ["machines": "machines"], mutation: ["start": "startSchedule"])
            ])
    }

    @Test("the feed schedulesChanged delegates to changes")
    func feeds() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let feeds = try Self.groups(of: fixture).map(\.feeds)
        await fixture.tearDown()

        #expect(feeds == [["schedulesChanged": "changes"]])
    }

    @Test("the SDL and the marks of the group are the schema and the marks of the endpoint")
    func sdlAndMarks() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let groups = try Self.groups(of: fixture)
        await fixture.tearDown()

        #expect(groups.map(\.sdl) == [fixture.graph.schema])
        #expect(groups.map(\.fieldMarks) == [fixture.graph.fieldMarks])
    }

    @Test("each field of the group delegates to a root field of the endpoint of the same root type")
    func delegates() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let group = try #require(try Self.groups(of: fixture).first)
        await fixture.tearDown()
        let schema = try buildSchema(source: group.sdl)
        let queries = Set(try #require(try schema.queryType?.fields().keys))
        let mutations = Set(try #require(try schema.mutationType?.fields().keys))

        #expect(
            [
                Set(group.standardFields.query.values).union(group.extraFields.query.values),
                Set(group.standardFields.mutation.values).union(group.extraFields.mutation.values)
            ] == [queries, mutations])
    }

    @Test("the group gives the endpoint of the tool, with a session and with no session", arguments: [nil, "s-1"])
    func endpoint(session: String?) async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let group = try #require(try Self.groups(of: fixture).first)
        await fixture.tearDown()

        let endpoint = try #require(group.endpoint(session) as? SchedulesGraph)
        #expect(endpoint === fixture.graph)
    }
}
