import Foundation
import FoundationModelsExtras
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins the pages of the lists of the `agents` endpoint: `agents` and
/// `schedules` give a `<Noun>Page` of 10 items with a cursor
/// (`ListPaging` of FoundationModelsExtras).
@Suite("Agents graph pages")
struct AgentsGraphPageTests {
    /// Another value of the `filter` of a list, as GraphQL text: a filter
    /// makes another list, thus a cursor of no filter does not open it.
    private static let otherFilter = #""other""#

    /// The arguments of each other list of the endpoint that requires some,
    /// as GraphQL text: the search needs a query.
    private static let otherLists = ["searchAgents": #"query: "other""#]

    /// Makes a layer with one agent for each id.
    ///
    /// - Parameter ids: The ids of the agents.
    /// - Returns: The layer. The test deletes it.
    /// - Throws: The error of the file system.
    private static func makeLayer(ids: [String]) throws -> TemporaryLayer {
        try TemporaryLayer.make(
            holding: Dictionary(uniqueKeysWithValues: ids.map { id in
                (AgentFolderFixture.documentPath(of: id), AgentFolderFixture.agentText(name: id))
            }))
    }

    /// Reads one page of `agents`.
    ///
    /// - Parameters:
    ///   - fixture: The endpoint.
    ///   - arguments: The arguments of the field, as GraphQL text.
    /// - Returns: The ids of the page, and its cursor of the next page.
    /// - Throws: The fault of the endpoint, or a failed requirement.
    private static func agentsPage(
        of fixture: AgentsGraphFixture, _ arguments: String
    ) async throws -> (ids: [String], next: String?) {
        let reply = try await fixture.run("{ agents(\(arguments)) { items { id } nextCursor } }")
        let page = try reply.object("agents")
        return (try reply.pageItems("agents").compactMap { $0["id"] as? String }, page["nextCursor"] as? String)
    }

    @Test("agents and its alias listAgents pass the page check of Extras", arguments: ["agents", "listAgents"])
    func theAgentsPassThePageCheck(field: String) async throws {
        let layer = try Self.makeLayer(ids: (1...GraphQLPageConformance.itemCount).map(AgentFolderFixture.numberedID))
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let problems = await GraphQLPageConformance.problems(
            ofList: field, on: fixture.graph, otherValues: ["filter": Self.otherFilter], otherLists: Self.otherLists)

        #expect(problems == [])
    }

    @Test("schedules passes the page check of Extras")
    func theSchedulesPassThePageCheck() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        for _ in 1...GraphQLPageConformance.itemCount {
            _ = await fixture.schedule(owner: nil)
        }

        let problems = await GraphQLPageConformance.problems(
            ofList: "schedules", on: fixture.graph,
            otherValues: ["filter": Self.otherFilter, "sessionId": "\"\(ULID().description)\""],
            otherLists: Self.otherLists)

        #expect(problems == [])
    }

    @Test("a page after the remove of the agent of the cursor and an add before it gives each other agent one time")
    func aChangeBeforeTheCursorLosesNoAgent() async throws {
        let ids = (1...5).map(AgentFolderFixture.numberedID)
        let layer = try Self.makeLayer(ids: ids)
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])
        let registry = try #require(fixture.registry)

        let first = try await Self.agentsPage(of: fixture, "first: 2")
        try layer.remove(AgentFolderFixture.numberedID(2))
        try layer.write(
            AgentFolderFixture.agentText(name: AgentFolderFixture.numberedID(0)),
            at: AgentFolderFixture.documentPath(of: AgentFolderFixture.numberedID(0)))
        try await registry.reload()
        let cursor = try #require(first.next)
        let second = try await Self.agentsPage(of: fixture, "after: \"\(cursor)\"")

        #expect(first.ids + second.ids == ids)
    }
}
