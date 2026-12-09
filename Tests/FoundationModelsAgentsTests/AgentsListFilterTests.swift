import Foundation
import FoundationModelsExtras
import Testing

@testable import FoundationModelsAgents

/// Pins the `filter` of the query `agents`. A filter is a query of the one
/// query syntax, which tests each item.
@Suite("Agents list filter")
struct AgentsListFilterTests {
    /// The agent whose description has the word of the filter.
    private static let loginAgent = "alpha"

    /// The agent whose description does not have it.
    private static let otherAgent = "beta"

    /// The word of the filter.
    private static let word = "login"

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

        let reply = try await fixture.run("{ agents(filter: \"login ) screen\") { items { id } } }")

        #expect(reply.codes == ["INVALID_QUERY"], "\(reply.text)")
    }
}
