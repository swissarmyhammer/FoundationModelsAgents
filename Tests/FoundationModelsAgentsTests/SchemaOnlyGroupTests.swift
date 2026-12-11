import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Pins the schema-only form of the groups `agents` and `schedules`: the same
/// SDL, marks, fields, feeds and name hints as the live group, with no store.
/// A host composes the one endpoint from it at its start, before a session
/// exists.
@Suite("The schema-only groups")
struct SchemaOnlyGroupTests {
    @Test("the schema-only group agents is the live group agents, with no store")
    func agentsGroupIsTheLiveGroup() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let live = try harness.runHarness.registry.agentsGraph().catalogGroup

        let problems = await GraphQLSchemaOnlyGroupCheck.problems(
            schemaOnly: try AgentsGraph.schemaOnlyGroup(), live: live, liveEndpointNameHints: AgentsGraph.nameHints)

        #expect(problems.isEmpty, "\(problems)")
    }

    @Test("the schema-only group schedules is the live group schedules, with no scheduler")
    func schedulesGroupIsTheLiveGroup() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let live = fixture.graph.catalogGroup

        let problems = await GraphQLSchemaOnlyGroupCheck.problems(
            schemaOnly: try SchedulesGraph.schemaOnlyGroup(), live: live,
            liveEndpointNameHints: SchedulesGraph.nameHints)
        await fixture.tearDown()

        #expect(problems.isEmpty, "\(problems)")
    }

    @Test(
        "a call of the endpoint of a schema-only group gets STORE_NOT_BOUND",
        arguments: ["agents", "schedules"])
    func callGetsStoreNotBound(group: String) async throws {
        // No registry, no scheduler and no fixture: the type of `schemaOnlyGroup()` takes none.
        let schemaOnly = try group == "agents" ? AgentsGraph.schemaOnlyGroup() : SchedulesGraph.schemaOnlyGroup()

        let text = try await schemaOnly.endpoint(nil).execute(
            query: "{ cursor }", variables: [:], operationName: nil, viewer: .testPerson)

        #expect(try GraphQLReply(text).codes == [SchemaOnlyGraphQLEndpoint.StoreNotBound.code], "\(text)")
    }

    @Test(
        "the endpoint of a schema-only group carries the schema that runs its documents",
        arguments: ["agents", "schedules"])
    func endpointCarriesTheExecutableSchema(group: String) throws {
        let schemaOnly = try group == "agents" ? AgentsGraph.schemaOnlyGroup() : SchedulesGraph.schemaOnlyGroup()

        let schema = schemaOnly.endpoint(nil).executableSchema

        #expect(schema != nil)
    }
}
