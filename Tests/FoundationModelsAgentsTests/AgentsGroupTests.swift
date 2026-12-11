import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Tests of the group `agents` of the unified GraphQL namespace (Extras
/// `docs/SHARED-SURFACES.md`, "The unified namespace", parts 3 to 5).
@Suite("The group agents")
struct AgentsGroupTests {
    /// The standard fields of the group, with the root field of the endpoint
    /// of each one.
    private static let standardFields = GraphQLCatalogGroup.Fields(
        query: [
            "list": "agents", "show": "agent", "search": "searchAgents", "diagnostics": "diagnostics",
            "cursor": "cursor"
        ],
        mutation: [
            "add": "addAgent", "update": "updateAgent", "trash": "trashAgent", "restore": "restoreAgent",
            "emptyTrash": "emptyTrash"
        ])

    /// The fields of the noun that are not standard: the work verbs and the
    /// run read `check` by their declared verbs, and `agentRuns` and
    /// `runCursor`, which are not a verb and a noun, by their package names.
    private static let extraFields = GraphQLCatalogGroup.Fields(
        query: ["check": "agentRun", "agentRuns": "agentRuns", "runCursor": "runCursor"],
        mutation: ["start": "startAgent", "send": "sendAgent", "cancel": "cancelAgent"])

    /// Gives the one group of the tool of a new harness.
    ///
    /// - Returns: The group, and the harness that the test deletes.
    /// - Throws: The error of the harness, or a failed requirement.
    private static func group() async throws -> (group: GraphQLCatalogGroup, harness: AgentsToolHarness) {
        let harness = try await AgentsToolHarness.make()
        let groups = harness.tool.graphQLGroups
        guard groups.count == 1, let group = groups.first else {
            try? harness.delete()
            throw GroupCountError(count: groups.count)
        }
        return (group, harness)
    }

    /// The error of a tool that does not give exactly one group.
    private struct GroupCountError: Error {
        /// The number of groups that the tool gives.
        let count: Int
    }

    @Test("the tool gives one group with the name agents")
    func name() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        #expect(group.name == "agents")
    }

    @Test("the owner of the group is the package FoundationModelsAgents")
    func owner() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        #expect(group.owner == "FoundationModelsAgents")
    }

    @Test("the group has the scope of the endpoint: the session folder")
    func scope() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        #expect(group.scope == .sessionFolder)
    }

    @Test("the group has the standard fields of the columns of the noun agent")
    func standardFields() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        #expect(group.standardFields == Self.standardFields)
    }

    @Test("the work verbs and the reads of the runs are fields of the group with their declared verbs")
    func extraFields() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        #expect(group.extraFields == Self.extraFields)
    }

    @Test("the feed agentsChanged delegates to changes, and agentsRunChanges to runChanges")
    func feeds() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        #expect(group.feeds == ["agentsChanged": "changes", "agentsRunChanges": "runChanges"])
    }

    @Test("the SDL of the group is the schema of the endpoint")
    func sdl() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        #expect(group.sdl == (try harness.runHarness.registry.agentsGraph().schema))
    }

    @Test("each field of the group delegates to a root field of the endpoint of the same root type")
    func delegates() async throws {
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }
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
        let (group, harness) = try await Self.group()
        defer { try? harness.delete() }

        let endpoint = try #require(group.endpoint(session) as? AgentsGraph)
        #expect(endpoint === (try harness.runHarness.registry.agentsGraph()))
    }
}
