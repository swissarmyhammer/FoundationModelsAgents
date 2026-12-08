import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// The Trash of the `agents` endpoint, the column `trash` of the catalog
/// contract (Extras docs/SHARED-SURFACES.md): `trashAgent` (and its alias
/// `removeAgent`), `restoreAgent` and `emptyTrash`, the item fields
/// `trashID`, `trashedAt` and `uncovered`, and `agents(filter: "is:trashed")`.
@Suite("Agents graph Trash")
struct AgentsGraphTrashTests {
    /// The id of the agent that the tests write.
    private static let id = "reviewer"

    /// The `trashAgent` mutation.
    private static let trashMutation = """
        mutation($input: TrashAgentInput!) { trashAgent(input: $input) { \
        id trashID trashedAt layer { name } uncovered { layer { name } } } }
        """

    /// The `restoreAgent` mutation.
    private static let restoreMutation =
        "mutation($input: RestoreAgentInput!) { restoreAgent(input: $input) { id trashID layer { name } } }"

    /// The `emptyTrash` mutation with an empty input: each field is optional.
    private static let emptyMutation = "mutation { emptyTrash(input: {}) { count ids } }"

    /// The query of the Trash.
    private static let trashQuery = "{ agents(filter: \"is:trashed\") { items { id trashID trashedAt } } }"

    /// The tag in the `AGENT.md` of the agent of a test of the tags.
    private static let fileTag = "file-tag"

    /// The tag in the facts entry of the agent of a test of the tags.
    private static let factsTag = "facts-tag"

    /// The facts file of the agents in the user layer.
    private static let factsPath = "agents.facts.yaml"

    /// The variables of a call on the agent ``id``.
    private static let idInput = AgentsGraphMutationTests.input(["id": .string(id)])

    /// The layers of a test, and the endpoint over them.
    private struct Side {
        /// The three layers.
        let layers: AgentsGraphMutationTests.Layers

        /// The endpoint.
        let fixture: AgentsGraphFixture

        /// Makes the layers with a valid agent for each id, and the endpoint.
        ///
        /// - Parameters:
        ///   - defaults: The ids of the defaults layer.
        ///   - user: The ids of the user layer.
        ///   - project: The ids of the project layer.
        /// - Returns: The side.
        /// - Throws: An error of the file system or of the load.
        static func make(defaults: [String] = [], user: [String] = [], project: [String] = []) async throws -> Side {
            let layers = try AgentsGraphMutationTests.Layers.make(defaults: defaults, user: user, project: project)
            return Side(layers: layers, fixture: try await layers.fixture())
        }

        /// Runs a document.
        ///
        /// - Parameters:
        ///   - document: The document.
        ///   - variables: The variables. The default has none.
        /// - Returns: The reply.
        /// - Throws: The fault of the endpoint.
        func run(_ document: String, _ variables: [String: Map] = [:]) async throws -> GraphQLReply {
            try await fixture.run(document, variables: variables)
        }
    }

    // MARK: - trashAgent

    @Test("trashAgent gives the trashed copy with its trash id")
    func trashGivesTheTrashID() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }

        let reply = try await side.run(Self.trashMutation, Self.idInput)

        #expect(try reply.object("trashAgent")["trashID"] is String, "\(reply.text)")
    }

    @Test("trashAgent moves the agent folder out of its layer")
    func trashMovesTheFolder() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }

        _ = try await side.run(Self.trashMutation, Self.idInput)

        #expect(!FileManager.default.fileExists(atPath: side.layers.documentURL(of: Self.id, in: side.layers.user).path))
    }

    @Test("trashAgent names the copy of a lower layer that applies now in uncovered")
    func trashNamesTheUncoveredCopy() async throws {
        let side = try await Side.make(user: [Self.id], project: [Self.id])
        defer { side.layers.delete() }

        let reply = try await side.run(Self.trashMutation, Self.idInput)
        let uncovered = try #require(try reply.object("trashAgent")["uncovered"] as? [String: Any], "\(reply.text)")

        #expect((uncovered["layer"] as? [String: Any])?["name"] as? String == "USER")
    }

    @Test("trashAgent of a copy that a higher layer covers names no uncovered copy")
    func trashOfACoveredCopyNamesNoCopy() async throws {
        let side = try await Side.make(user: [Self.id], project: [Self.id])
        defer { side.layers.delete() }

        let reply = try await side.run(
            Self.trashMutation, AgentsGraphMutationTests.input(["id": .string(Self.id), "layer": .string("USER")]))

        #expect(try reply.object("trashAgent")["uncovered"] is NSNull, "\(reply.text)")
    }

    @Test("trashAgent of an agent that only the defaults layer holds gives the corrective of a read-only item")
    func trashOfAReadOnlyAgentGivesTheCorrective() async throws {
        let side = try await Side.make(defaults: [Self.id])
        defer { side.layers.delete() }

        let reply = try await side.run(Self.trashMutation, Self.idInput)

        #expect(reply.text.contains(Trash.readOnlyCorrective(id: Self.id, noun: "agent")), "\(reply.text)")
    }

    @Test("removeAgent is trashAgent")
    func removeAgentIsTrashAgent() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }

        let reply = try await side.run("mutation { removeAgent(input: {id: \"\(Self.id)\"}) { trashID } }")

        #expect(reply.codes.isEmpty, "\(reply.text)")
    }

    // MARK: - restoreAgent

    @Test("restoreAgent puts the agent back, and gives the live agent")
    func restorePutsTheAgentBack() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)

        let reply = try await side.run(Self.restoreMutation, Self.idInput)

        #expect(try reply.object("restoreAgent")["trashID"] is NSNull, "\(reply.text)")
    }

    @Test("restoreAgent over a live agent of the layer of the copy gives AGENT_EXISTS")
    func restoreOverALiveAgentIsRefused() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)
        try side.layers.user.write(AgentFolderFixture.agentText(name: Self.id), at: AgentFolderFixture.documentPath(of: Self.id))

        let reply = try await side.run(Self.restoreMutation, Self.idInput)

        #expect(reply.codes == ["AGENT_EXISTS"], "\(reply.text)")
    }

    @Test("restoreAgent of an id that is not in the Trash gives NOT_FOUND")
    func restoreOfAMissingCopyIsNotFound() async throws {
        let side = try await Side.make()
        defer { side.layers.delete() }

        let reply = try await side.run(Self.restoreMutation, Self.idInput)

        #expect(reply.codes == ["NOT_FOUND"], "\(reply.text)")
    }

    // MARK: - emptyTrash

    @Test("emptyTrash with no input is refused: the input is required, and the copy stays in the Trash")
    func emptyTrashNeedsItsInput() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)

        let refused = try await side.run("mutation { emptyTrash { count ids } }")
        let emptied = try await side.run(Self.emptyMutation)

        #expect(refused.data?["emptyTrash"] == nil, "\(refused.text)")
        #expect(refused.text.contains("input"), "\(refused.text)")
        #expect(try emptied.object("emptyTrash")["count"] as? Int == 1, "\(emptied.text)")
    }

    @Test("emptyTrash with an empty input deletes each trashed agent, and gives their ids")
    func emptyTrashGivesTheIDs() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)

        let reply = try await side.run(Self.emptyMutation)

        #expect(try reply.object("emptyTrash")["ids"] as? [String] == [Self.id], "\(reply.text)")
    }

    @Test("the input of emptyTrash has the type EmptyTrashAgentsInput")
    func emptyTrashInputTypeNamesTheNoun() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)

        let reply = try await side.run(
            "mutation($input: EmptyTrashAgentsInput!) { emptyTrash(input: $input) { count } }",
            ["input": .dictionary([:])])

        #expect(try reply.object("emptyTrash")["count"] as? Int == 1, "\(reply.text)")
    }

    @Test("emptyTrash gives the count of the deleted copies")
    func emptyTrashGivesTheCount() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)

        let reply = try await side.run(Self.emptyMutation)

        #expect(try reply.object("emptyTrash")["count"] as? Int == 1, "\(reply.text)")
    }

    @Test("emptyTrash with ids that select no copy gives NOT_FOUND")
    func emptyTrashOfMissingIDsIsNotFound() async throws {
        let side = try await Side.make()
        defer { side.layers.delete() }

        let reply = try await side.run("mutation { emptyTrash(input: {ids: [\"\(Self.id)\"]}) { count } }")

        #expect(reply.codes == ["NOT_FOUND"], "\(reply.text)")
    }

    // MARK: - The Trash in the list

    @Test("agents with is:trashed gives the trashed copies, newest first")
    func theTrashIsAList() async throws {
        let side = try await Side.make(user: [Self.id], project: [Self.id])
        defer { side.layers.delete() }
        let first = try await side.run(Self.trashMutation, Self.idInput).object("trashAgent")["trashID"] as? String
        let second = try await side.run(Self.trashMutation, Self.idInput).object("trashAgent")["trashID"] as? String

        let items = try await side.run(Self.trashQuery).pageItems("agents")

        #expect(items.map { $0["trashID"] as? String } == [second, first])
    }

    @Test("agents with no filter leaves out the Trash")
    func thePlainListHidesTheTrash() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)

        let items = try await side.run("{ agents { items { id } } }").pageItems("agents")

        #expect(items.isEmpty)
    }

    @Test("a trashed copy in the list gives the time of its trash")
    func aTrashedCopyGivesItsTime() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }
        _ = try await side.run(Self.trashMutation, Self.idInput)

        let items = try await side.run(Self.trashQuery).pageItems("agents")

        #expect(items.map { ($0["trashedAt"] as? String).flatMap { try? Date($0, strategy: .iso8601) } != nil } == [true])
    }

    @Test("a trashed copy gives the tags of its file in the Trash, not the tags of the facts entry of its id")
    func aTrashedCopyGivesTheTagsOfItsFile() async throws {
        let side = try await Side.make()
        defer { side.layers.delete() }
        let text = AgentFolderFixture.agentText(name: Self.id).replacingOccurrences(
            of: "---\n", with: "---\ntags: [\(Self.fileTag)]\n", options: .anchored)
        try side.layers.project.write(text, at: AgentFolderFixture.documentPath(of: Self.id))
        try side.layers.user.write("\(Self.id):\n  tags: [\(Self.factsTag)]\n", at: Self.factsPath)
        let fixture = try await side.layers.fixture()
        _ = try await fixture.run(Self.trashMutation, variables: Self.idInput)

        let items = try await fixture.run("{ agents(filter: \"is:trashed\") { items { tags } } }").pageItems("agents")

        #expect(items.map { $0["tags"] as? [String] } == [[Self.fileTag]])
    }

    @Test("searchAgents with a query that names trashed gives the corrective of the Trash")
    func aSearchOfTheTrashGivesTheCorrective() async throws {
        let side = try await Side.make(user: [Self.id])
        defer { side.layers.delete() }

        let reply = try await side.run("{ searchAgents(query: \"is:trashed\") { items { item { id } } } }")

        #expect(reply.text.contains(Trash.searchCorrective(nouns: "agents")), "\(reply.text)")
    }
}
