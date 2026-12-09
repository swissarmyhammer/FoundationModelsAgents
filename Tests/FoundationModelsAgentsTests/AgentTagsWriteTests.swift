import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Pins `tag agent` and `untag agent` of the `agents` tool, `addTags` and
/// `removeTags` of `updateAgent`, and the one shared write
/// (`CatalogTags.write`) under them and under `edit agent`
/// (`docs/SHARED-SURFACES.md` of FoundationModelsExtras, section "Tags").
@Suite("Agent tags writes")
struct AgentTagsWriteTests {
    /// The id of the agent of each test.
    private static let id = "reviewer"

    /// The path of the `AGENT.md` of ``id`` in a layer.
    private static let path = AgentFolderFixture.documentPath(of: id)

    /// The path of the facts file of the agents in a layer.
    private static let factsPath = "agents.facts.yaml"

    /// The text of an agent with more frontmatter lines.
    ///
    /// - Parameter lines: The lines after `name` and `description`.
    /// - Returns: The text of the `AGENT.md`.
    private static func text(_ lines: String...) -> String {
        (["---", "name: \(id)", "description: Reviews."] + lines + ["---", "Review.", ""]).joined(separator: "\n")
    }

    /// The text of an agent whose frontmatter is one flow mapping, which the
    /// line edit refuses.
    private static let flowText = "---\n{name: \(id), description: Reviews.}\n---\nReview.\n"

    /// The tags of the frontmatter of a text.
    ///
    /// - Parameter text: The text of an `AGENT.md`.
    /// - Returns: The tags of the top-level key `tags`.
    private static func tags(in text: String) -> [String] {
        let frontmatter = FrontmatterDocument.split(text: text).frontmatter
        return frontmatter.flatMap(AgentFrontmatter.decode)?.fileTags ?? []
    }

    // MARK: - The tool

    @Test("tag agent writes the tags into the AGENT.md of a writable agent", arguments: ["tag agent", "label agent"])
    func tagWritesTheFile(op: String) async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.text("tags: [a]")])
        defer { fixture.delete() }

        let answer = try await fixture.perform(op, #""tags": ["b"]"#)

        #expect(Self.tags(in: try fixture.user.text(at: Self.path)) == ["a", "b"], "\(answer)")
        #expect(fixture.registry.catalog().tags(of: Self.id) == ["a", "b"])
    }

    @Test("untag agent removes the tags from the file and from the facts entry", arguments: ["untag agent", "unlabel agent"])
    func untagRemovesFromBoth(op: String) async throws {
        let fixture = try await Fixture.make(
            user: [Self.path: Self.text("tags: [a, b]"), Self.factsPath: "\(Self.id):\n  tags: [b, c]\n"])
        defer { fixture.delete() }

        let answer = try await fixture.perform(op, #""tags": ["b", "c"]"#)

        #expect(Self.tags(in: try fixture.user.text(at: Self.path)) == ["a"], "\(answer)")
        #expect(fixture.registry.catalog().tags(of: Self.id) == ["a"])
    }

    @Test("tag agent of a read-only agent writes the facts file of the user layer, and no AGENT.md")
    func tagOfReadOnlyWritesFacts() async throws {
        let fixture = try await Fixture.make(defaults: [Self.path: Self.text()])
        defer { fixture.delete() }
        let defaultsBefore = try TemporaryLayer.snapshot(of: [fixture.defaults])

        let answer = try await fixture.perform("tag agent", #""tags": ["urgent"]"#)

        #expect(try fixture.user.text(at: Self.factsPath).contains("urgent"), "\(answer)")
        #expect(try TemporaryLayer.snapshot(of: [fixture.defaults]) == defaultsBefore)
        #expect(fixture.registry.catalog().tags(of: Self.id) == ["urgent"])
    }

    @Test("untag agent of a tag of a read-only file is refused, also when the facts entry has it")
    func untagOfReadOnlyFileTagIsRefused() async throws {
        let fixture = try await Fixture.make(
            defaults: [Self.path: Self.text("tags: [core]")], user: [Self.factsPath: "\(Self.id):\n  tags: [core]\n"])
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.perform("untag agent", #""tags": ["core"]"#)

        #expect(answer == AgentWriterError.readOnlyFileTag(id: Self.id, tag: "core").toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test("untag agent of a tag that only metadata.tags has is refused")
    func untagOfNestedTagIsRefused() async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.text("metadata:", "  tags: [old]")])
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.perform("untag agent", #""tags": ["old"]"#)

        #expect(ToolErrorAnswer(answer)?.code == "INVALID_AGENT", "\(answer)")
        #expect(ToolErrorAnswer(answer)?.correction?.hasPrefix("Move the tags of ") == true, "\(answer)")
        #expect(ToolErrorAnswer(answer)?.correction?.hasSuffix(" to the top-level key tags.") == true)
        #expect(try fixture.snapshot() == before)
    }

    @Test("an empty tag is refused with INVALID_TAGS")
    func emptyTagIsRefused() async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.text()])
        defer { fixture.delete() }

        let answer = try await fixture.perform("tag agent", #""tags": [" "]"#)

        #expect(answer == AgentWriterError.invalidTags(.empty(tag: " ")).toolAnswer)
    }

    @Test("a frontmatter that the line edit refuses gives UNEDITABLE_FILE in the tool", arguments: ["tag agent", "edit agent"])
    func uneditableFileInTheTool(op: String) async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.flowText])
        defer { fixture.delete() }

        let answer = try await fixture.perform(op, #""tags": ["a"], "description": "New.""#)

        #expect(ToolErrorAnswer(answer)?.code == CatalogTags.Code.uneditableFile, "\(answer)")
    }

    // MARK: - The endpoint

    @Test("updateAgent with addTags and removeTags gives the new tags")
    func updateAgentChangesTags() async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.text("tags: [a, b]")])
        defer { fixture.delete() }

        let reply = try await fixture.update(["addTags": ["c"], "removeTags": ["a"]])

        #expect(try reply.object("updateAgent")["tags"] as? [String] == ["b", "c"], "\(reply.text)")
        #expect(Self.tags(in: try fixture.user.text(at: Self.path)) == ["b", "c"])
    }

    @Test("updateAgent with addTags of a read-only agent writes the facts file")
    func updateAgentOfReadOnlyWritesFacts() async throws {
        let fixture = try await Fixture.make(defaults: [Self.path: Self.text()])
        defer { fixture.delete() }

        let reply = try await fixture.update(["addTags": ["urgent"]])

        #expect(try reply.object("updateAgent")["tags"] as? [String] == ["urgent"], "\(reply.text)")
    }

    @Test("updateAgent of a frontmatter that the line edit refuses gives UNEDITABLE_FILE", arguments: [true, false])
    func updateAgentGivesUneditableFile(withTags: Bool) async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.flowText])
        defer { fixture.delete() }
        let tags: [String: Map] = withTags ? ["addTags": ["a"]] : [:]

        let reply = try await fixture.update(tags.merging(["description": "New."]) { $1 })

        #expect(reply.codes == [CatalogTags.Code.uneditableFile], "\(reply.text)")
    }

    @Test("updateAgent with content and a tag change is refused with INVALID_AGENT")
    func contentWithTagsIsRefused() async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.text()])
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let reply = try await fixture.update(["content": .string(Self.text("tags: [x]")), "addTags": ["a"]])

        #expect(reply.codes == ["INVALID_AGENT"])
        #expect(
            reply.text.contains(
                "The new content holds the key tags; give the tags there, or change them in a call of their own."))
        #expect(try fixture.snapshot() == before)
    }

    @Test("updateAgent with a tag that the facts entry has moves the tag into the file")
    func addedTagLeavesTheFacts() async throws {
        let fixture = try await Fixture.make(
            user: [Self.path: Self.text(), Self.factsPath: "\(Self.id):\n  tags: [a, b]\n"])
        defer { fixture.delete() }

        _ = try await fixture.update(["addTags": ["a"]])

        #expect(Self.tags(in: try fixture.user.text(at: Self.path)) == ["a"])
        #expect(CatalogItemFacts(fileURL: fixture.user.root.appending(path: Self.factsPath)).facts(of: Self.id)?.tags == ["b"])
    }
}

/// A `defaults < user < project` stack in temporary folders, and the tool
/// and the endpoint over a loaded registry of it.
private struct Fixture {
    /// The read-only defaults layer.
    let defaults: TemporaryLayer

    /// The user layer.
    let user: TemporaryLayer

    /// The project layer.
    let project: TemporaryLayer

    /// The tool and its runner.
    let harness: AgentsToolHarness

    /// The registry of the runner.
    var registry: AgentRegistry {
        harness.runHarness.registry
    }

    /// Makes the three layers with the files that a test gives.
    ///
    /// - Parameters:
    ///   - defaults: The files of the defaults layer, by path.
    ///   - user: The files of the user layer, by path.
    ///   - project: The files of the project layer, by path.
    /// - Returns: The fixture. The test deletes it.
    /// - Throws: The error of the file system, or of the harness.
    static func make(
        defaults: [String: String] = [:], user: [String: String] = [:], project: [String: String] = [:]
    ) async throws -> Fixture {
        let defaultsLayer = try TemporaryLayer.make(holding: defaults)
        let userLayer = try TemporaryLayer.make(holding: user)
        let projectLayer = try TemporaryLayer.make(holding: project)
        let registry = AgentRegistry(
            layers: [defaultsLayer.layer(source: .defaults), userLayer.userLayer, projectLayer.layer], watchService: nil)
        return Fixture(
            defaults: defaultsLayer, user: userLayer, project: projectLayer,
            harness: try await AgentsToolHarness.make(registry: registry))
    }

    /// Runs an operation with the `id` of the agent and more JSON fields
    /// through `OperationTool.perform(_:)` (``AgentsToolHarness/perform(arguments:)``):
    /// the tag and edit operations are in GraphQL only.
    ///
    /// - Parameters:
    ///   - op: The op.
    ///   - fields: The other fields, as JSON members.
    /// - Returns: The answer of the operation, or the text of the refusal.
    /// - Throws: The error of the operation.
    func perform(_ op: String, _ fields: String) async throws -> String {
        try await harness.perform(
            arguments: GeneratedContent(json: #"{"op": "\#(op)", "id": "reviewer", \#(fields)}"#))
    }

    /// Runs `updateAgent` of the agent with more input fields.
    ///
    /// - Parameter fields: The other fields of the input.
    /// - Returns: The response.
    /// - Throws: The fault of the endpoint.
    func update(_ fields: [String: Map]) async throws -> GraphQLReply {
        try await AgentsGraphFixture.run(
            "mutation($input: UpdateAgentInput!) { updateAgent(input: $input) { id tags } }",
            variables: AgentsGraphMutationTests.input(fields.merging(["id": "reviewer"]) { $1 }),
            on: try registry.agentsGraph())
    }

    /// Reads each item of the three layers.
    ///
    /// - Returns: The contents of each item, by its path.
    /// - Throws: The error of the file system.
    func snapshot() throws -> [String: Data] {
        try TemporaryLayer.snapshot(of: [defaults, user, project])
    }

    /// Removes the folders.
    func delete() {
        try? harness.delete()
        for layer in [defaults, user, project] {
            try? layer.delete()
        }
    }
}
