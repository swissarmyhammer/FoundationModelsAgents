import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsAgents

/// Pins the pages of the lists of the `agents` endpoint: `agents` and
/// `schedules` give a `<Noun>Page` of 10 items with a cursor
/// (`ListPaging` of FoundationModelsExtras).
@Suite("Agents graph pages")
struct AgentsGraphPageTests {
    /// Gives the id of the agent with a number, so that the ids sort in the
    /// order of their numbers.
    ///
    /// - Parameter number: The number.
    /// - Returns: The id, for example `agent-07`.
    private static func agentID(_ number: Int) -> String {
        String(format: "agent-%02d", number)
    }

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
        let layer = try Self.makeLayer(ids: (1...GraphQLPageConformance.itemCount).map(Self.agentID))
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        #expect(await GraphQLPageConformance.problems(ofList: field, on: fixture.graph) == [])
    }

    @Test("schedules passes the page check of Extras")
    func theSchedulesPassThePageCheck() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        for _ in 1...GraphQLPageConformance.itemCount {
            _ = await fixture.schedule(owner: nil)
        }

        #expect(await GraphQLPageConformance.problems(ofList: "schedules", on: fixture.graph) == [])
    }

    @Test("a page after the remove of the agent of the cursor and an add before it gives each other agent one time")
    func aChangeBeforeTheCursorLosesNoAgent() async throws {
        let ids = (1...5).map(Self.agentID)
        let layer = try Self.makeLayer(ids: ids)
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])
        let registry = try #require(fixture.registry)

        let first = try await Self.agentsPage(of: fixture, "first: 2")
        try layer.remove(Self.agentID(2))
        try layer.write(
            AgentFolderFixture.agentText(name: Self.agentID(0)),
            at: AgentFolderFixture.documentPath(of: Self.agentID(0)))
        try await registry.reload()
        let cursor = try #require(first.next)
        let second = try await Self.agentsPage(of: fixture, "after: \"\(cursor)\"")

        #expect(first.ids + second.ids == ids)
    }
}
