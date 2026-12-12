@testable import FoundationModelsAgents
import Testing

/// Pins that each endpoint builds its schema once per process: a built schema is never freed, so each
/// instance of an endpoint, and the schema-only group, share the one.
@Suite("The shared schemas")
struct SharedSchemaTests {
    @Test("each build of the schema of agents gives the one schema")
    func agentsSchemaIsShared() throws {
        #expect(try AgentsGraphAPI.makeSchema() === AgentsGraphAPI.makeSchema())
    }

    @Test("each build of the schema of schedules gives the one schema")
    func schedulesSchemaIsShared() throws {
        #expect(try SchedulesGraphAPI.makeSchema() === SchedulesGraphAPI.makeSchema())
    }

    @Test("many endpoint instances hold the schema that the builder gives")
    func instancesHoldTheSharedSchema() async throws {
        let shared = try SchedulesGraphAPI.makeSchema()
        let first = try await SchedulesGraphFixture.make()
        let second = try await SchedulesGraphFixture.make()
        let held = try [first, second].map { try SchedulesGraphAPI(feed: $0.graph.feed).schema }

        #expect(held.allSatisfy { $0 === shared })
        await first.tearDown()
        await second.tearDown()
    }
}
