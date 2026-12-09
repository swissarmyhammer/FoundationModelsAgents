import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// The `agents` GraphQL endpoint (AG-8, EXTRAS-9): the contract of the
/// endpoint, and the `agents` and `agent(id:)` queries over the catalog of
/// one registry.
///
/// Each test writes its agents into a ``TemporaryLayer`` and reads them
/// through ``AgentsGraphFixture``.
@Suite("Agents graph")
struct AgentsGraphTests {
    // MARK: - Constants

    /// The name of the golden file of the schema, under `Tests/Fixtures`.
    private static let goldenFileName = "agents.graphql"

    /// The folder of the golden files, relative to the package root.
    private static let goldenFolder = "Tests/Fixtures"

    /// The id of a second agent next to ``AgentFolderFixture/helperID``.
    private static let reviewerID = "reviewer"

    /// An id that no agent has.
    private static let unknownID = "nobody"

    /// A valid agent id of digits only, which an Int literal also names.
    private static let decimalID = "42"

    /// The `model` value of the agent with each key.
    private static let model = "flash"

    /// The `color` value of the agent with each key.
    private static let color = "blue"

    /// The `AgentLayerName` of a project layer.
    private static let projectLayerName = "PROJECT"

    /// The `AgentLayerName` of a user layer.
    private static let userLayerName = "USER"

    /// The `AgentLayerName` of a marketplace layer.
    private static let marketplaceLayerName = "MARKETPLACE"

    /// The op of the `list agents` operation of the `agents` tool.
    private static let listOperation = "list agents"

    /// The code of the error before the first load of the registry.
    private static let catalogNotLoadedCode = "CATALOG_NOT_LOADED"

    /// The name of the subscription of the changes of the catalog.
    private static let changesField = "changes"

    /// The text of an agent file with each key that the `Agent` type gives:
    /// the model cannot see it, and it is not a slash command.
    private static let agentWithEachKey = """
        ---
        name: \(AgentFolderFixture.helperID)
        description: \(AgentFolderFixture.description)
        model: \(model)
        color: \(color)
        background: true
        disable-model-invocation: true
        user-invocable: false
        ---

        \(AgentFolderFixture.body)
        """

    // MARK: - The endpoint contract

    /// The open problems of the endpoint check that are work of other cards:
    /// none.
    private static let knownEndpointProblems: [KnownProblem] = []

    /// The endpoint has the name `agents`, the version `3`, the scope of the
    /// session folder, an SDL schema that builds, the response conventions
    /// of the toolkit and each rule of EXTRAS-9 but the known problems
    /// (``knownEndpointProblems``).
    ///
    /// The test gives a `ManualRunClock` that it never advances, thus a wait
    /// of the check on its clock never ends, and the result does not depend
    /// on the real time.
    @Test func theEndpointConforms() async throws {
        let layer = try TemporaryLayer.make(holdingAgent: AgentFolderFixture.helperID)
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(registry: AgentRegistry(layers: [layer.layer], watchService: nil))

        let problems = await GraphQLEndpointConformance.problems(
            of: fixture.graph, scope: .sessionFolder, codes: AgentsGraphError.codes, clock: ManualRunClock())

        KnownProblem.expect(problems, known: Self.knownEndpointProblems)
        #expect(fixture.graph.name == "agents")
        #expect(fixture.graph.version == "3")
    }

    /// A subscription that resumes before one change of the catalog stored
    /// that one change: the endpoint states one stored response.
    @Test func aCursorBeforeOneChangeStatesOneStoredResponse() async throws {
        let layer = try TemporaryLayer.make(holdingAgent: AgentFolderFixture.helperID)
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.layer], watchService: nil)
        let fixture = try await AgentsGraphFixture.make(registry: registry)
        let cursor = try await Self.cursorBeforeOneChange(of: fixture, registry: registry, layer: layer)

        let count = await fixture.graph.storedResponseCount(
            ofSubscription: "subscription($after: String) { \(Self.changesField)(after: $after) { cursor } }",
            variables: ["after": .string(cursor)], operationName: nil)

        #expect(count == 1)
    }

    /// A subscription with no cursor gives only the changes after its start,
    /// thus the endpoint states no stored response.
    @Test func noCursorStatesNoStoredResponse() async throws {
        let fixture = try await AgentsGraphFixture.make(layers: [])

        let count = await fixture.graph.storedResponseCount(
            ofSubscription: "subscription { \(Self.changesField) { cursor } }", variables: [:], operationName: nil)

        #expect(count == 0)
    }

    /// The schedules moved to the `schedules` endpoint (``SchedulesGraph``):
    /// a root field of the schedules is an unknown field of the `agents`
    /// endpoint, not an alias.
    @Test(
        arguments: [
            "{ schedules { items { id } } }", "{ schedule(id: \"morning\") { id } }", "{ scheduleCursor }",
            "mutation { removeSchedule(input: { id: \"morning\" }) { id } }"
        ])
    func aFieldOfTheSchedulesIsUnknown(document: String) async throws {
        let fixture = try await AgentsGraphFixture.make(layers: [])

        let reply = try await fixture.run(document)

        #expect(reply.codes == [GraphQLToolkitError.graphQLValidationFailed(detail: "").code], "\(reply.text)")
    }

    /// The subscription of the changes of the schedules moved to the
    /// `schedules` endpoint: the `agents` endpoint states no count for it.
    @Test func theScheduleChangesAreNotASubscription() async throws {
        let fixture = try await AgentsGraphFixture.make(layers: [])

        let count = await fixture.graph.storedResponseCount(
            ofSubscription: "subscription { scheduleChanges { cursor } }", variables: [:], operationName: nil)

        #expect(count == nil)
    }

    /// A cursor that the change log cannot resume after gives the one
    /// response with `RESYNC_REQUIRED`.
    @Test func aCursorOfAnotherRunStatesOneStoredResponse() async throws {
        let fixture = try await AgentsGraphFixture.make(layers: [])

        let count = await fixture.graph.storedResponseCount(
            ofSubscription: "subscription { \(Self.changesField)(after: \"another-run:1\") { cursor } }",
            variables: [:], operationName: nil)

        #expect(count == 1)
    }

    /// Each type, field, argument and enum value of the schema has a
    /// description, because a client learns the schema with introspection.
    @Test func eachPartOfTheSchemaHasADescription() async throws {
        let fixture = try await AgentsGraphFixture.make(layers: [])

        let undescribed = try GraphQLSchemaDescriptions.undescribed(in: buildSchema(source: fixture.graph.schema))

        #expect(undescribed.isEmpty)
    }

    /// The SDL schema is the schema in the golden file.
    @Test func theSchemaMatchesTheGoldenFile() async throws {
        let fixture = try await AgentsGraphFixture.make(layers: [])
        let goldenFile = PackageRoot.directory
            .appendingPathComponent(Self.goldenFolder)
            .appendingPathComponent(Self.goldenFileName)

        #expect(GraphQLSchemaGolden.problems(of: fixture.graph.schema, against: goldenFile).isEmpty)
    }

    /// The user edits agents in place (D190), thus the schema has the
    /// mutations of the agents. The work verbs `startAgent`, `sendAgent` and
    /// `cancelAgent` are mutations too. The mutations of the schedules are in
    /// the `schedules` endpoint.
    @Test func theSchemaHasTheMutationsOfTheAgents() async throws {
        let fixture = try await AgentsGraphFixture.make(layers: [])

        let schema = try buildSchema(source: fixture.graph.schema)
        let mutation = try #require(schema.mutationType)
        let fields = try mutation.fields().keys.sorted()

        #expect(
            fields == [
                "addAgent", "cancelAgent", "emptyTrash", "restoreAgent", "sendAgent", "startAgent", "trashAgent",
                "updateAgent"
            ])
    }

    // MARK: - Queries

    /// `agents` gives each agent of the catalog, sorted by id.
    @Test func agentsGivesEachAgentOfTheCatalog() async throws {
        let layer = try Self.makeLayer(ids: [Self.reviewerID, AgentFolderFixture.helperID])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let reply = try await fixture.run(AgentsGraphFixture.agentsQuery)
        let ids = try reply.pageItems("agents").map { $0["id"] as? String }

        #expect(reply.codes.isEmpty)
        #expect(ids == [AgentFolderFixture.helperID, Self.reviewerID])
    }

    /// `agent(id:)` gives the keys of one agent, its visibility, and its
    /// layer. A local agent has no marketplace.
    @Test func agentGivesTheFieldsOfOneAgent() async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: AgentFolderFixture.helperID): Self.agentWithEachKey
        ])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let agent = try await fixture.agent(AgentFolderFixture.helperID).object("agent")
        let agentLayer = try #require(agent["layer"] as? [String: Any])

        #expect(agent["id"] as? String == AgentFolderFixture.helperID)
        #expect(agent["name"] as? String == AgentFolderFixture.helperID)
        #expect(agent["description"] as? String == AgentFolderFixture.description)
        #expect(agent["model"] as? String == Self.model)
        #expect(agent["color"] as? String == Self.color)
        #expect(agent["background"] as? Bool == true)
        #expect(agent["enabled"] as? Bool == true)
        #expect(agent["isModelVisible"] as? Bool == false)
        #expect(agent["isUserInvocable"] as? Bool == false)
        #expect(agent["isDefault"] as? Bool == false)
        #expect(agent["marketplace"] is NSNull)
        #expect(agent["marketplaceId"] is NSNull)
        #expect(agentLayer["name"] as? String == Self.projectLayerName)
        #expect(agentLayer["root"] as? String == layer.root.path)
    }

    /// An id that no agent has gives `null`, and no error.
    @Test func anUnknownIDGivesNull() async throws {
        let layer = try Self.makeLayer(ids: [AgentFolderFixture.helperID])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let reply = try await fixture.agent(Self.unknownID)

        #expect(reply.codes.isEmpty)
        #expect(reply.isNull("agent"))
    }

    /// The `id` argument is an `ID`, thus it also takes an Int: an Int
    /// literal finds the agent whose id is its decimal text, and the output
    /// id is that text as a String.
    @Test func anIntIDFindsTheAgentOfItsDecimalText() async throws {
        let layer = try Self.makeLayer(ids: [Self.decimalID])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let reply = try await fixture.run("{ agent(id: \(Self.decimalID)) { id } }")

        #expect(reply.codes.isEmpty)
        #expect(try reply.object("agent")["id"] as? String == Self.decimalID)
    }

    /// The root `AGENT.md` of a local layer is the default agent: its id is
    /// `default`, and `isDefault` is `true`.
    @Test func theRootDocumentIsTheDefaultAgent() async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.documentName: AgentFolderFixture.agentText(name: AgentFolderFixture.displayName)
        ])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.userLayer])

        let agent = try await fixture.agent(AgentFolderFixture.defaultAgentID).object("agent")
        let agentLayer = try #require(agent["layer"] as? [String: Any])

        #expect(agent["id"] as? String == AgentFolderFixture.defaultAgentID)
        #expect(agent["isDefault"] as? Bool == true)
        #expect(agentLayer["name"] as? String == Self.userLayerName)
    }

    /// The `name` field gives the `name` key of the default agent: its
    /// display name, not its id.
    @Test func theDefaultAgentGivesItsDisplayName() async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.documentName: AgentFolderFixture.agentText(name: AgentFolderFixture.displayName)
        ])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.userLayer])

        let agent = try await fixture.agent(AgentFolderFixture.defaultAgentID).object("agent")

        #expect(agent["name"] as? String == AgentFolderFixture.displayName)
    }

    /// The `name` field gives the id when the file has no `name` key.
    @Test func anAgentWithNoNameKeyGivesItsID() async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: Self.reviewerID): """
                ---
                description: \(AgentFolderFixture.description)
                ---

                \(AgentFolderFixture.body)
                """
        ])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let agent = try await fixture.agent(Self.reviewerID).object("agent")

        #expect(agent["name"] as? String == Self.reviewerID)
    }

    /// An agent of a marketplace layer gives the marketplace that holds it:
    /// its id and the commit of its snapshot.
    @Test func aMarketplaceAgentGivesItsMarketplace() async throws {
        let provider = try await FixtureMarketplaceProvider.make()
        defer { try? provider.delete() }
        let fixture = try await AgentsGraphFixture.make(
            registry: AgentRegistry(marketplaces: provider, stack: DotfolderStack(layers: []), watchService: nil))
        let id = try #require(FixtureMarketplaceProvider.agentIDs.first)

        let agent = try await fixture.agent(id).object("agent")
        let marketplace = try #require(agent["marketplace"] as? [String: Any])
        let agentLayer = try #require(agent["layer"] as? [String: Any])

        #expect(marketplace["id"] as? String == FixtureMarketplaceProvider.marketplaceID)
        #expect(agent["marketplaceId"] as? String == FixtureMarketplaceProvider.marketplaceID)
        #expect(marketplace["sha"] as? String == provider.sha)
        #expect(agentLayer["name"] as? String == Self.marketplaceLayerName)
    }

    /// The `path` field of an agent in the agent folder form of a local layer
    /// gives `<root>/<id>/AGENT.md`.
    @Test func anAgentFolderGivesThePathOfItsDocument() async throws {
        let layer = try Self.makeLayer(ids: [Self.reviewerID])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let agent = try await fixture.agent(Self.reviewerID).object("agent")
        let path = try #require(agent["path"] as? String)

        #expect(
            URL(fileURLWithPath: path).canonicalPath
                == layer.root.appendingPathComponent(AgentFolderFixture.documentPath(of: Self.reviewerID)).canonicalPath)
    }

    /// The `path` field of the default agent gives the root `AGENT.md` of its
    /// layer: `<root>/AGENT.md`.
    @Test func theDefaultAgentGivesThePathOfTheRootDocument() async throws {
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.documentName: AgentFolderFixture.agentText(name: AgentFolderFixture.displayName)
        ])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.userLayer])

        let agent = try await fixture.agent(AgentFolderFixture.defaultAgentID).object("agent")
        let path = try #require(agent["path"] as? String)

        #expect(
            URL(fileURLWithPath: path).canonicalPath
                == layer.root.appendingPathComponent(AgentDocumentPath.documentName).canonicalPath)
    }

    /// The `path` field of a marketplace agent gives
    /// `<marketplace root>/agents/<id>/AGENT.md`, under the root of its layer,
    /// and the file exists.
    @Test func aMarketplaceAgentGivesThePathOfItsDocument() async throws {
        let provider = try await FixtureMarketplaceProvider.make()
        defer { try? provider.delete() }
        let fixture = try await AgentsGraphFixture.make(
            registry: AgentRegistry(marketplaces: provider, stack: DotfolderStack(layers: []), watchService: nil))
        let id = try #require(FixtureMarketplaceProvider.agentIDs.first)

        let agent = try await fixture.agent(id).object("agent")
        let path = try #require(agent["path"] as? String)
        let root = try #require((agent["layer"] as? [String: Any])?["root"] as? String)

        #expect(
            URL(fileURLWithPath: path).canonicalPath
                == URL(fileURLWithPath: root).appendingPathComponent("agents/\(id)/\(AgentDocumentPath.documentName)")
                .canonicalPath)
        #expect(FileManager.default.fileExists(atPath: path))
    }

    /// Before the first load of the registry, the catalog is empty because
    /// the registry read no file. The endpoint refuses the query with
    /// `CATALOG_NOT_LOADED`, and does not give an empty list.
    @Test func aQueryBeforeTheFirstLoadIsRefused() async throws {
        let layer = try Self.makeLayer(ids: [AgentFolderFixture.helperID])
        defer { try? layer.delete() }
        let graph = try AgentsGraph(registry: AgentRegistry(layers: [layer.layer], watchService: nil))

        let reply = try await AgentsGraphFixture.run(AgentsGraphFixture.agentsQuery, on: graph)

        #expect(reply.codes == [Self.catalogNotLoadedCode])
    }

    // MARK: - A strict document

    /// A name that the endpoint rewrote before, and the real name that the
    /// correction of its refusal offers.
    struct WrongName: Sendable, CustomTestStringConvertible {
        /// The document with the wrong name.
        let document: String

        /// The real name.
        let realName: String

        var testDescription: String {
            document
        }
    }

    /// The names that the endpoint rewrote before: a field, an argument, a
    /// field of an `input`, and an argument of the subscription.
    static let wrongNames = [
        WrongName(document: "{ listAgents { items { id } } }", realName: "agents"),
        WrongName(document: "{ getAgent(id: \"\(AgentFolderFixture.helperID)\") { id } }", realName: "agent"),
        WrongName(document: "{ agent(name: \"\(AgentFolderFixture.helperID)\") { id } }", realName: "id"),
        WrongName(document: "mutation { runAgent(input: { name: \"x\", prompt: \"y\" }) { id } }", realName: "startAgent"),
        WrongName(document: "mutation { stopAgent(input: { id: \"x\" }) { id } }", realName: "cancelAgent"),
        WrongName(document: "subscription { changes(since: \"0\") { cursor } }", realName: "after"),
        WrongName(document: "{ diagnostics { items { agent } } }", realName: "id")
    ]

    /// The endpoint rewrites no name: a wrong name fails validation, and the
    /// correction offers the real name.
    @Test("a wrong name fails with a correction that offers the real name", arguments: wrongNames)
    func aWrongNameFailsWithACorrection(wrong: WrongName) async throws {
        let layer = try Self.makeLayer(ids: [AgentFolderFixture.helperID])
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let reply = try await fixture.run(wrong.document)

        #expect(reply.refusesWrongName(offering: wrong.realName), "\(reply.text)")
    }

    // MARK: - One port

    /// `list agents` of the `agents` tool and the endpoint read the catalog
    /// of one registry: after a reload, both give the new agent.
    @Test func listAgentsAndTheEndpointReadOneRegistry() async throws {
        let layer = try Self.makeLayer(ids: [AgentFolderFixture.helperID])
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.layer], watchService: nil)
        let harness = try await AgentsToolHarness.make(registry: registry)
        defer { try? harness.delete() }
        let graph = try AgentsGraph(registry: registry)
        try layer.write(
            AgentFolderFixture.agentText(name: Self.reviewerID), at: AgentFolderFixture.documentPath(of: Self.reviewerID))

        try await registry.reload()
        let listing = try await harness.perform(Self.listOperation)
        let reply = try await AgentsGraphFixture.run("{ agents { items { id } } }", on: graph)
        let ids = try reply.pageItems("agents").map { $0["id"] as? String }

        #expect(listing.contains(Self.reviewerID))
        #expect(ids == [AgentFolderFixture.helperID, Self.reviewerID])
    }

    // MARK: - Helpers

    /// Gives the cursor that the endpoint gives before one catalog change.
    ///
    /// The change adds ``reviewerID`` to `layer`, and reloads `registry`. A
    /// reload returns after its change is in the change log, thus the first
    /// response of the subscription comes at once from the buffer of the log.
    ///
    /// - Parameters:
    ///   - fixture: The endpoint of `registry`.
    ///   - registry: The loaded registry over `layer`.
    ///   - layer: The layer that gets the new agent.
    /// - Returns: The cursor before the change.
    /// - Throws: The error of the file system, of the reload, or a failed
    ///   requirement when the endpoint gives no cursor.
    private static func cursorBeforeOneChange(
        of fixture: AgentsGraphFixture, registry: AgentRegistry, layer: TemporaryLayer
    ) async throws -> String {
        let cursor = try #require(try await fixture.run("{ cursor }").data?["cursor"] as? String)
        try layer.write(AgentFolderFixture.agentText(name: reviewerID), at: AgentDocumentPath.of(reviewerID))
        try await registry.reload()
        return cursor
    }

    /// Makes a layer with one valid agent for each id.
    ///
    /// - Parameter ids: The ids of the agents.
    /// - Returns: The layer. The test deletes it.
    /// - Throws: The error of the file system.
    static func makeLayer(ids: [String]) throws -> TemporaryLayer {
        try TemporaryLayer.make(holding: Dictionary(uniqueKeysWithValues: ids.map { id in
            (AgentFolderFixture.documentPath(of: id), AgentFolderFixture.agentText(name: id))
        }))
    }
}
