import Foundation
import FoundationModelsExtras
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins the `filter` of each list of the catalog: `list agents` and the
/// query `agents`, `list schedules` and the query `schedules`. A filter is a
/// query of the one query syntax, which tests each item.
@Suite("Agents list filter")
struct AgentsListFilterTests {
    /// The agent whose description has the word of the filter.
    private static let loginAgent = "alpha"

    /// The agent whose description does not have it.
    private static let otherAgent = "beta"

    /// The word of the filter.
    private static let word = "login"

    /// The title of the schedule that the filter keeps.
    private static let keptTitle = "tidy"

    /// The answer of `list schedules` when no scheduled agent passes the
    /// filter.
    private static let noMatch = "No scheduled agent matches this filter."

    /// Makes the endpoint over a layer with ``loginAgent`` and ``otherAgent``.
    ///
    /// - Returns: The endpoint and its layer. The test deletes the layer.
    /// - Throws: The error of the file system, or of the load.
    private static func agentsFixture() async throws -> (AgentsGraphFixture, TemporaryLayer) {
        let layer = try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: loginAgent):
                AgentFolderFixture.agentText(name: loginAgent, description: "Reviews the login code."),
            AgentFolderFixture.documentPath(of: otherAgent):
                AgentFolderFixture.agentText(name: otherAgent, description: "Writes the tests.")
        ])
        return (try await AgentsGraphFixture.make(layers: [layer.layer]), layer)
    }

    @Test("the agents query keeps only the agents that pass the filter")
    func theAgentsQueryTakesTheFilter() async throws {
        let (fixture, layer) = try await Self.agentsFixture()
        defer { try? layer.delete() }

        let reply = try await fixture.run("{ agents(filter: \"\(Self.word)\") { items { id } } }")

        #expect(try reply.pageItems("agents").compactMap { $0["id"] as? String } == [Self.loginAgent])
    }

    @Test("a filter of the agents query that does not parse gives INVALID_QUERY")
    func aWrongFilterOfTheAgentsQueryIsRefused() async throws {
        let (fixture, layer) = try await Self.agentsFixture()
        defer { try? layer.delete() }

        let reply = try await fixture.run("{ agents(filter: \"(login\") { items { id } } }")

        #expect(reply.codes == ["INVALID_QUERY"], "\(reply.text)")
    }

    @Test("the schedules query keeps only the schedules that pass the filter")
    func theSchedulesQueryTakesTheFilter() async throws {
        let fixture = try await ScheduleGraphFixture.make()
        defer { fixture.delete() }
        let kept = await fixture.schedule(owner: nil, name: Self.keptTitle)
        _ = await fixture.schedule(owner: nil, name: "audit")

        let reply = try await fixture.run("{ schedules(filter: \"\(Self.keptTitle)\") { items { id } } }")

        #expect(try reply.pageItems("schedules").compactMap { $0["id"] as? String } == [kept.id.description])
    }

    @Test("list schedules keeps only the scheduled agents that pass the filter, as the schedules query does")
    func listSchedulesTakesTheFilter() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        for title in [Self.keptTitle, "audit"] {
            _ = await harness.runner.schedule(
                AgentScheduleRequest(
                    agent: ScheduleGraphFixture.agent, prompt: "Review.", spec: .interval(seconds: 600), name: title,
                    owner: nil))
        }
        let ids = await harness.runner.scheduledTasks(owner: nil).map { ($0.name, $0.id.description) }

        let listed = try await harness.call("list schedules", ["filter": Self.keptTitle])
        let none = try await harness.call("list schedules", ["filter": "nothing-like-this"])
        let wrong = try await harness.call("list schedules", ["filter": "(tidy"])

        for (title, id) in ids {
            #expect(listed.contains(id) == (title == Self.keptTitle), "\(listed)")
        }
        #expect(none == Self.noMatch, "\(none)")
        #expect(wrong.hasPrefix("INVALID_QUERY: "), "\(wrong)")
    }
}
