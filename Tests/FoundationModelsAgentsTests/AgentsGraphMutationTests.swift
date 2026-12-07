import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// The agent mutations of the `agents` endpoint (D190): `addAgent`,
/// `updateAgent` and `removeAgent`, with the writer of the `add agent`,
/// `edit agent` and `remove agent` operations of the `agents` tool.
///
/// Each test makes a user layer and a project layer, and a defaults layer
/// when it needs a read-only copy.
@Suite("Agents graph mutations")
struct AgentsGraphMutationTests {
    // MARK: - Constants

    /// The id of the agent that the tests write.
    private static let id = "reviewer"

    /// The id of an agent that no layer holds.
    private static let unknownID = "nobody"

    /// An id that the id rule refuses.
    private static let invalidID = "Bad_Name"

    /// The description of a new agent.
    private static let description = "Reviews a change."

    /// The new description of an update.
    private static let newDescription = "Reviews a change with care."

    /// The body of a new agent.
    private static let body = "You review the change."

    /// The `color` value of a new agent.
    private static let color = "green"

    /// The display name of the default agent.
    private static let displayName = "Default"

    /// The path of a different file of an agent, relative to its folder.
    private static let notesPath = "notes.md"

    /// The text of a different file of an agent.
    private static let notesText = "- Check the error paths."

    /// The full text of a valid `AGENT.md` of ``id``.
    private static let agentText = AgentFolderFixture.agentText(
        name: id, description: newDescription, body: body)

    /// The full text of an `AGENT.md` of ``id`` with no description: a
    /// warning of the rule table.
    private static let noDescriptionText = "---\nname: \(id)\n---\n\(body)\n"

    /// One value for each separate field of the inputs of `addAgent` and
    /// `updateAgent`.
    private static let separateFields: [(name: String, value: Map)] = [
        ("name", .string(id)), ("description", .string(description)), ("model", .string("flash")),
        ("color", .string(color)), ("background", .bool(true)), ("enabled", .bool(true)), ("body", .string(body)),
    ]

    /// The fields of an `Agent` that each mutation selects.
    private static let agentFields = "{ id name description model color body enabled layer { name root } }"

    /// The `addAgent` mutation.
    private static let addMutation =
        "mutation($input: AddAgentInput!) { addAgent(input: $input) \(agentFields) }"

    /// The `updateAgent` mutation.
    private static let updateMutation =
        "mutation($input: UpdateAgentInput!) { updateAgent(input: $input) \(agentFields) }"

    /// The `removeAgent` mutation.
    private static let removeMutation =
        "mutation($input: RemoveAgentInput!) { removeAgent(input: $input) { id layer agent \(agentFields) } }"

    // MARK: - addAgent

    /// `addAgent` with no layer writes `<user root>/<id>/AGENT.md`, and gives
    /// the new agent with its name, description, color and body.
    @Test func addAgentWritesTheUserLayer() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.addMutation,
            variables: Self.input([
                "id": .string(Self.id), "description": .string(Self.description), "color": .string(Self.color),
                "body": .string(Self.body),
            ]))
        let agent = try reply.object("addAgent")
        let layer = try #require(agent["layer"] as? [String: Any])

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(agent["id"] as? String == Self.id)
        #expect(agent["name"] as? String == Self.id)
        #expect(agent["description"] as? String == Self.description)
        #expect(agent["color"] as? String == Self.color)
        #expect((agent["body"] as? String)?.contains(Self.body) == true)
        #expect(layer["name"] as? String == "USER")
        #expect(FileManager.default.fileExists(atPath: layers.documentURL(of: Self.id, in: layers.user).path))
    }

    /// `addAgent` with `enabled` makes an agent with that state. With no
    /// `enabled`, the agent is on.
    @Test(arguments: [nil, true, false] as [Bool?])
    func addAgentTakesEnabled(enabled: Bool?) async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        var fields: [String: Map] = ["id": .string(Self.id), "description": .string(Self.description)]
        fields["enabled"] = enabled.map { Map.bool($0) }

        let reply = try await fixture.run(Self.addMutation, variables: Self.input(fields))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("addAgent")["enabled"] as? Bool == enabled ?? true)
    }

    /// `addAgent` with the layer `PROJECT` writes the project layer.
    @Test func addAgentWritesTheProjectLayer() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.addMutation,
            variables: Self.input([
                "id": .string(Self.id), "description": .string(Self.description), "layer": .string("PROJECT"),
            ]))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(FileManager.default.fileExists(atPath: layers.documentURL(of: Self.id, in: layers.project).path))
        #expect(!FileManager.default.fileExists(atPath: layers.documentURL(of: Self.id, in: layers.user).path))
    }

    /// `addAgent` of an id that the layer holds gives `AGENT_EXISTS`.
    @Test func addAgentOfAnIDThatTheLayerHoldsIsRefused() async throws {
        let layers = try Layers.make(user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.addMutation, variables: Self.input(["id": .string(Self.id), "description": .string(Self.description)]))

        #expect(reply.codes == ["AGENT_EXISTS"])
    }

    /// `addAgent` with an id that the id rule refuses, or with an empty
    /// description, gives `INVALID_AGENT` and writes no file.
    @Test(arguments: [(invalidID, description), (id, "  ")])
    func addAgentOfAnInvalidAgentIsRefused(id: String, description: String) async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.addMutation, variables: Self.input(["id": .string(id), "description": .string(description)]))

        #expect(reply.codes == ["INVALID_AGENT"], "\(reply.text)")
        #expect(!FileManager.default.fileExists(atPath: layers.documentURL(of: id, in: layers.user).path))
    }

    // MARK: - updateAgent

    /// `updateAgent` with only a description writes the description. The
    /// body and the other frontmatter keys stay.
    @Test func updateAgentChangesOnlyTheGivenFields() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        try layers.user.write(
            """
            ---
            name: \(Self.id)
            description: \(Self.description)
            color: \(Self.color)
            skills: [kanban]
            ---
            \(Self.body)
            """, at: AgentFolderFixture.documentPath(of: Self.id))
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.updateMutation,
            variables: Self.input(["id": .string(Self.id), "description": .string(Self.newDescription)]))
        let agent = try reply.object("updateAgent")
        let text = try String(contentsOf: layers.documentURL(of: Self.id, in: layers.user), encoding: .utf8)

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(agent["description"] as? String == Self.newDescription)
        #expect(agent["color"] as? String == Self.color)
        #expect((agent["body"] as? String)?.contains(Self.body) == true)
        #expect(text.contains("kanban"))
    }

    /// `updateAgent` of the default agent writes its display name.
    @Test func updateAgentWritesTheDisplayNameOfTheDefaultAgent() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        try layers.user.write(
            AgentFolderFixture.agentText(name: AgentFolderFixture.displayName), at: AgentDocumentPath.documentName)
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.updateMutation,
            variables: Self.input([
                "id": .string(AgentFolderFixture.defaultAgentID), "name": .string(Self.displayName),
            ]))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("updateAgent")["name"] as? String == Self.displayName)
    }

    /// `updateAgent` with no layer writes the writable layer of the highest
    /// precedence that holds the agent: the project layer over the user
    /// layer.
    @Test func updateAgentWithNoLayerWritesTheHighestLayer() async throws {
        let layers = try Layers.make(user: [Self.id], project: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.updateMutation,
            variables: Self.input(["id": .string(Self.id), "description": .string(Self.newDescription)]))
        let projectText = try String(contentsOf: layers.documentURL(of: Self.id, in: layers.project), encoding: .utf8)
        let userText = try String(contentsOf: layers.documentURL(of: Self.id, in: layers.user), encoding: .utf8)

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(projectText.contains(Self.newDescription))
        #expect(!userText.contains(Self.newDescription))
    }

    /// `updateAgent` of an id that no layer holds gives `NOT_FOUND`.
    @Test func updateAgentOfAnUnknownIDIsNotFound() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.updateMutation,
            variables: Self.input(["id": .string(Self.unknownID), "description": .string(Self.newDescription)]))

        #expect(reply.codes == ["NOT_FOUND"])
    }

    /// `updateAgent` of an agent that only the defaults layer holds gives
    /// `AGENT_READ_ONLY`, and writes no file.
    @Test func updateAgentOfADefaultsAgentIsReadOnly() async throws {
        let layers = try Layers.make(defaults: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.updateMutation,
            variables: Self.input(["id": .string(Self.id), "description": .string(Self.newDescription)]))

        #expect(reply.codes == ["AGENT_READ_ONLY"])
        #expect(!FileManager.default.fileExists(atPath: layers.documentURL(of: Self.id, in: layers.user).path))
    }

    /// `updateAgent` that would give a file with a warning, here an empty
    /// description, gives `INVALID_AGENT` and does not change the file.
    @Test func updateAgentThatBreaksTheFileIsRefused() async throws {
        let layers = try Layers.make(user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let url = layers.documentURL(of: Self.id, in: layers.user)
        let before = try String(contentsOf: url, encoding: .utf8)

        let reply = try await fixture.run(
            Self.updateMutation, variables: Self.input(["id": .string(Self.id), "description": .string("")]))

        #expect(reply.codes == ["INVALID_AGENT"], "\(reply.text)")
        #expect(try String(contentsOf: url, encoding: .utf8) == before)
    }

    /// `updateAgent` with `enabled` turns the agent off and on again. Each
    /// call gives one change, and the body stays.
    @Test func updateAgentTurnsTheAgentOffAndOn() async throws {
        let layers = try Layers.make(user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let current = try await fixture.run("{ agent(id: \"\(Self.id)\") { body } }")
        let body = try #require(try current.object("agent")["body"] as? String)

        for enabled in [false, true] {
            let start = try await ChangeEvent.cursor(of: fixture.graph)
            let reply = try await fixture.run(
                Self.updateMutation, variables: Self.input(["id": .string(Self.id), "enabled": .bool(enabled)]))
            let end = try await ChangeEvent.cursor(of: fixture.graph)
            try #require(end != start, "\(reply.text)")
            let event = try await ChangeEvent.first(after: start, of: fixture.graph)

            #expect(reply.codes.isEmpty, "\(reply.text)")
            #expect(try reply.object("updateAgent")["enabled"] as? Bool == enabled)
            #expect(try reply.object("updateAgent")["body"] as? String == body)
            #expect(event.ids.changed == [Self.id])
            #expect(event.cursor == end)
        }
    }

    /// `updateAgent` with the state that the agent has writes no file and
    /// gives no change.
    @Test func updateAgentToTheSameStateWritesNothing() async throws {
        let layers = try Layers.make(user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let before = try TemporaryLayer.snapshot(of: [layers.user])
        let start = try await ChangeEvent.cursor(of: fixture.graph)

        let reply = try await fixture.run(
            Self.updateMutation, variables: Self.input(["id": .string(Self.id), "enabled": .bool(true)]))

        #expect(try reply.object("updateAgent")["enabled"] as? Bool == true)
        #expect(try TemporaryLayer.snapshot(of: [layers.user]) == before)
        #expect(try await ChangeEvent.cursor(of: fixture.graph) == start)
    }

    /// `updateAgent` with `enabled` of an agent that only the defaults layer
    /// holds gives `AGENT_READ_ONLY`.
    @Test func updateAgentCannotTurnOffADefaultsAgent() async throws {
        let layers = try Layers.make(defaults: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.updateMutation, variables: Self.input(["id": .string(Self.id), "enabled": .bool(false)]))

        #expect(reply.codes == ["AGENT_READ_ONLY"])
    }

    // MARK: - content and path

    /// `addAgent` with `content` writes the text as it is.
    @Test func addAgentWritesTheContent() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.addMutation,
            variables: Self.input(["id": .string(Self.id), "content": .string(Self.agentText)]))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("addAgent")["description"] as? String == Self.newDescription)
        #expect(try layers.user.text(at: AgentFolderFixture.documentPath(of: Self.id)) == Self.agentText)
    }

    /// `updateAgent` with `content` replaces the full `AGENT.md`.
    @Test(arguments: [nil, AgentDocumentPath.documentName] as [String?])
    func updateAgentWritesTheContent(path: String?) async throws {
        let layers = try Layers.make(user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        var fields: [String: Map] = ["id": .string(Self.id), "content": .string(Self.agentText)]
        fields["path"] = path.map { Map.string($0) }

        let reply = try await fixture.run(Self.updateMutation, variables: Self.input(fields))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("updateAgent")["description"] as? String == Self.newDescription)
        #expect(try layers.user.text(at: AgentFolderFixture.documentPath(of: Self.id)) == Self.agentText)
    }

    /// `updateAgent` with `path` writes a different file of the folder. The
    /// rules of the `AGENT.md` do not apply to it, and the `AGENT.md` stays.
    @Test func updateAgentWritesAnotherFile() async throws {
        let layers = try Layers.make(user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let document = AgentFolderFixture.documentPath(of: Self.id)
        let before = try layers.user.text(at: document)

        let reply = try await fixture.run(
            Self.updateMutation,
            variables: Self.input([
                "id": .string(Self.id), "path": .string(Self.notesPath), "content": .string(Self.notesText),
            ]))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try layers.user.text(at: "\(Self.id)/\(Self.notesPath)") == Self.notesText)
        #expect(try layers.user.text(at: document) == before)
    }

    /// A path that goes out of the agent folder gives `INVALID_AGENT`, and
    /// changes no file.
    @Test(arguments: ["", "../x.md", "/tmp/x.md", "a/../../x.md"])
    func updateAgentWithAnUnsafePathIsRefused(path: String) async throws {
        try await Self.expectInvalid(
            Self.updateMutation,
            ["id": .string(Self.id), "path": .string(path), "content": .string(Self.notesText)], user: [Self.id])
    }

    /// `content` with one separate field gives `INVALID_AGENT`, and changes no
    /// file.
    @Test(arguments: separateFields.map(\.name))
    func contentWithASeparateFieldIsRefused(field: String) async throws {
        let value = try #require(Self.separateFields.first { $0.name == field }?.value)
        let fields: [String: Map] = ["id": .string(Self.id), "content": .string(Self.agentText), field: value]

        try await Self.expectInvalid(Self.updateMutation, fields, user: [Self.id])
        try await Self.expectInvalid(Self.addMutation, fields, user: [])
    }

    /// `path` with no `content` gives `INVALID_AGENT`, also with a separate
    /// field, and changes no file.
    @Test func pathWithNoContentIsRefused() async throws {
        let fields: [String: Map] = ["id": .string(Self.id), "path": .string(Self.notesPath)]

        try await Self.expectInvalid(Self.updateMutation, fields, user: [Self.id])
        try await Self.expectInvalid(
            Self.updateMutation, fields.merging(["body": .string(Self.body)]) { given, _ in given }, user: [Self.id])
    }

    /// `addAgent` with no `content` and no `description` gives
    /// `INVALID_AGENT`, and writes no file.
    @Test func addAgentWithNoContentAndNoDescriptionIsRefused() async throws {
        try await Self.expectInvalid(
            Self.addMutation, ["id": .string(Self.id), "body": .string(Self.body)], user: [])
    }

    /// A `content` that gives the `AGENT.md` a new finding, or that has no
    /// frontmatter, gives `INVALID_AGENT` and changes no file. The path cannot
    /// go around the rule.
    @Test(arguments: [noDescriptionText, notesText])
    func contentThatBreaksTheFileIsRefused(content: String) async throws {
        let fields: [String: Map] = ["id": .string(Self.id), "content": .string(content)]

        try await Self.expectInvalid(Self.addMutation, fields, user: [])
        try await Self.expectInvalid(Self.updateMutation, fields, user: [Self.id])
        for path in [AgentDocumentPath.documentName, "./\(AgentDocumentPath.documentName)"] {
            try await Self.expectInvalid(
                Self.updateMutation, fields.merging(["path": .string(path)]) { given, _ in given }, user: [Self.id])
        }
    }

    // MARK: - removeAgent

    /// `removeAgent` with no layer deletes the project copy, and gives the
    /// user copy that stays.
    @Test func removeAgentGivesTheCopyThatStays() async throws {
        let layers = try Layers.make(user: [Self.id], project: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(Self.removeMutation, variables: Self.input(["id": .string(Self.id)]))
        let payload = try reply.object("removeAgent")
        let stays = try #require(payload["agent"] as? [String: Any])
        let staysLayer = try #require(stays["layer"] as? [String: Any])

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(payload["layer"] as? String == "PROJECT")
        #expect(staysLayer["name"] as? String == "USER")
        #expect(!FileManager.default.fileExists(atPath: layers.documentURL(of: Self.id, in: layers.project).path))
    }

    /// `removeAgent` of the last copy gives no agent that stays.
    @Test func removeAgentOfTheLastCopyGivesNoAgent() async throws {
        let layers = try Layers.make(user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.removeMutation, variables: Self.input(["id": .string(Self.id), "layer": .string("USER")]))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try reply.object("removeAgent")["agent"] is NSNull)
    }

    /// `removeAgent` of a copy that a higher layer hides gives the agent that
    /// applies: the project copy.
    @Test func removeAgentOfAHiddenCopyGivesTheAgentThatApplies() async throws {
        let layers = try Layers.make(user: [Self.id], project: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(
            Self.removeMutation, variables: Self.input(["id": .string(Self.id), "layer": .string("USER")]))
        let payload = try reply.object("removeAgent")
        let agent = try #require(payload["agent"] as? [String: Any])
        let layer = try #require(agent["layer"] as? [String: Any])

        #expect(payload["id"] as? String == Self.id)
        #expect(payload["layer"] as? String == "USER")
        #expect(layer["name"] as? String == "PROJECT")
    }

    /// `removeAgent` of an agent that only the defaults layer holds gives
    /// `AGENT_READ_ONLY`.
    @Test func removeAgentOfADefaultsAgentIsReadOnly() async throws {
        let layers = try Layers.make(defaults: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()

        let reply = try await fixture.run(Self.removeMutation, variables: Self.input(["id": .string(Self.id)]))

        #expect(reply.codes == ["AGENT_READ_ONLY"])
        #expect(FileManager.default.fileExists(atPath: layers.documentURL(of: Self.id, in: layers.defaults).path))
    }

    // MARK: - The read-only layers

    /// Each mutation that names a read-only layer gives `AGENT_READ_ONLY`,
    /// and changes no file.
    @Test(arguments: ["DEFAULTS", "MARKETPLACE"], [addMutation, updateMutation, removeMutation])
    func aWriteToAReadOnlyLayerIsRefused(layer: String, mutation: String) async throws {
        let layers = try Layers.make(defaults: [Self.id], user: [Self.id])
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let folders = [layers.defaults, layers.user, layers.project]
        let before = try TemporaryLayer.snapshot(of: folders)
        var fields: [String: Map] = ["id": .string(Self.id), "layer": .string(layer)]
        if mutation != Self.removeMutation {
            fields["description"] = .string(Self.newDescription)
        }

        let reply = try await fixture.run(mutation, variables: Self.input(fields))

        #expect(reply.codes == ["AGENT_READ_ONLY"], "\(reply.text)")
        #expect(try TemporaryLayer.snapshot(of: folders) == before)
    }

    // MARK: - Changes and clients

    /// Each mutation gives one change event on the `changes` subscription.
    @Test func aMutationGivesAChangeEvent() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let cursor = try #require(try await fixture.run("{ cursor }").data?["cursor"] as? String)

        let reply = try await fixture.run(
            Self.addMutation, variables: Self.input(["id": .string(Self.id), "description": .string(Self.description)]))
        try #require(reply.codes.isEmpty, "\(reply.text)")
        let stream = try await fixture.graph.subscribe(
            query: "subscription($after: String) { changes(after: $after) { added } }",
            variables: ["after": .string(cursor)], operationName: nil, viewer: nil)
        let first = try #require(try await stream.first { _ in true })
        let added = try GraphQLReply(first).object("changes")["added"] as? [String]

        #expect(added == [Self.id])
    }

    /// An external client cannot write: each mutation gives
    /// `EXTERNAL_CLIENT_READ_ONLY` and writes no file. A device of the user
    /// can write.
    @Test func anExternalClientCannotWrite() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let variables = Self.input(["id": .string(Self.id), "description": .string(Self.description)])

        let external = try GraphQLReply(
            await fixture.graph.execute(
                query: Self.addMutation, variables: variables, operationName: nil,
                viewer: GraphQLViewer(clientId: "phone", trust: .external)))
        let externalWrote = FileManager.default.fileExists(
            atPath: layers.documentURL(of: Self.id, in: layers.user).path)
        let device = try GraphQLReply(
            await fixture.graph.execute(
                query: Self.addMutation, variables: variables, operationName: nil,
                viewer: GraphQLViewer(clientId: "mac", trust: .userDevice)))

        #expect(external.codes == ["EXTERNAL_CLIENT_READ_ONLY"])
        #expect(!externalWrote)
        #expect(device.codes.isEmpty, "\(device.text)")
    }

    /// A body whose template does not parse gives `INVALID_AGENT` and changes
    /// no file, as a separate field and as the `content` of the file.
    @Test func aBodyThatDoesNotParseIsRefused() async throws {
        let body = "{% if tools %}Use the tools."
        let content = AgentFolderFixture.agentText(name: Self.id, body: body)

        for fields in [["description": .string(Self.description), "body": .string(body)], ["content": .string(content)]]
            as [[String: Map]] {
            let input = fields.merging(["id": .string(Self.id)]) { given, _ in given }
            try await Self.expectInvalid(Self.addMutation, input, user: [])
            try await Self.expectInvalid(Self.updateMutation, input, user: [Self.id])
        }
    }

    /// The endpoint of the registry, ``AgentRegistry/agentsGraph()``, writes
    /// too: it reloads the registry after the write.
    @Test func theEndpointOfTheRegistryWrites() async throws {
        let layers = try Layers.make()
        defer { layers.delete() }
        let registry = layers.registry()
        try await registry.load()

        let reply = try await AgentsGraphFixture.run(
            Self.addMutation, variables: Self.input(["id": .string(Self.id), "description": .string(Self.description)]),
            on: try registry.agentsGraph())

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(registry.catalog().definition(named: Self.id) != nil)
    }

    // MARK: - Helpers

    /// Runs a mutation, and expects `INVALID_AGENT` and no change of a file.
    ///
    /// - Parameters:
    ///   - mutation: The mutation.
    ///   - fields: The fields of the input.
    ///   - user: The ids of the agents of the user layer.
    /// - Throws: The fault of the endpoint, or of the file system.
    private static func expectInvalid(_ mutation: String, _ fields: [String: Map], user: [String]) async throws {
        let layers = try Layers.make(user: user)
        defer { layers.delete() }
        let fixture = try await layers.fixture()
        let before = try TemporaryLayer.snapshot(of: [layers.user, layers.project])

        let reply = try await fixture.run(mutation, variables: input(fields))

        #expect(reply.codes == ["INVALID_AGENT"], "\(fields): \(reply.text)")
        #expect(try TemporaryLayer.snapshot(of: [layers.user, layers.project]) == before)
    }

    /// The variables of a mutation: one `input` object.
    ///
    /// - Parameter fields: The fields of the input.
    /// - Returns: The variables.
    static func input(_ fields: [String: Map]) -> [String: Map] {
        ["input": .dictionary(.init(uniqueKeysWithValues: fields.sorted { $0.key < $1.key }))]
    }

    /// A defaults layer, a user layer and a project layer, each in its own
    /// temporary folder.
    private struct Layers {
        /// The read-only defaults layer.
        let defaults: TemporaryLayer

        /// The user layer.
        let user: TemporaryLayer

        /// The project layer.
        let project: TemporaryLayer

        /// Makes the three layers, each with a valid agent for each id.
        ///
        /// - Parameters:
        ///   - defaults: The ids of the agents of the defaults layer.
        ///   - user: The ids of the agents of the user layer.
        ///   - project: The ids of the agents of the project layer.
        /// - Returns: The layers.
        /// - Throws: An error of the file system.
        static func make(defaults: [String] = [], user: [String] = [], project: [String] = []) throws -> Layers {
            let layers = Layers(
                defaults: try TemporaryLayer.makeEmpty(), user: try TemporaryLayer.makeEmpty(),
                project: try TemporaryLayer.makeEmpty())
            for (layer, ids) in [(layers.defaults, defaults), (layers.user, user), (layers.project, project)] {
                for id in ids {
                    try layer.write(AgentFolderFixture.agentText(name: id), at: AgentFolderFixture.documentPath(of: id))
                }
            }
            return layers
        }

        /// A registry over the three layers, not loaded.
        ///
        /// - Returns: The registry.
        func registry() -> AgentRegistry {
            AgentRegistry(layers: [
                DotfolderStack.Layer(source: .defaults, root: defaults.root), user.userLayer, project.layer,
            ])
        }

        /// The loaded registry over the three layers and its endpoint.
        ///
        /// - Returns: The fixture.
        /// - Throws: The error of the load.
        func fixture() async throws -> AgentsGraphFixture {
            try await AgentsGraphFixture.make(registry: registry())
        }

        /// The URL of the document of an agent folder of one layer.
        ///
        /// - Parameters:
        ///   - id: The id of the agent.
        ///   - layer: The layer.
        /// - Returns: `<root>/<id>/AGENT.md`.
        func documentURL(of id: String, in layer: TemporaryLayer) -> URL {
            layer.root.appending(path: AgentFolderFixture.documentPath(of: id))
        }

        /// Deletes the three folders.
        func delete() {
            for layer in [defaults, user, project] {
                try? layer.delete()
            }
        }
    }
}
