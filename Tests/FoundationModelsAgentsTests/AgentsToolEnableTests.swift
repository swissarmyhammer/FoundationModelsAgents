import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins `enable agent` and `disable agent` of the `agents` tool (D251): the
/// `enabled` key that they write, the layer, and the one change event.
///
/// `AgentsAliasesTests` pins the names of the `id`, and the corrective of a
/// call that names two agents.
@Suite("Agents tool enable and disable")
struct AgentsToolEnableTests {
    // MARK: - Constants

    /// The id of the agent that the tests switch.
    private static let id = "reviewer"

    /// The path of the `AGENT.md` of ``id`` in a layer.
    private static let path = AgentFolderFixture.documentPath(of: id)

    /// The body of each agent file. It has no newline at its end.
    private static let body = "\nYou review code.\n\n- Check `enabled: maybe`."

    /// The text of an `AGENT.md` of ``id`` with a list key and a key that the
    /// package does not know.
    ///
    /// - Parameter enabled: The `enabled` value as the file writes it, or
    ///   `nil` for no such key.
    /// - Returns: The file text.
    private static func agentText(enabled: String? = nil) -> String {
        let enabledLine = enabled.map { "enabled: \($0)\n" } ?? ""
        return "---\nname: \(id)\ndescription: Reviews code.\n\(enabledLine)skills: [kanban]\nteam: core\n---\n\(body)"
    }

    // MARK: - The write

    @Test(
        "each operation writes the key as a boolean, keeps the rest of the file, and gives one change",
        arguments: [
            ("disable agent", nil, false), ("disable agent", "true", false), ("enable agent", "false", true),
            ("enable agent", "\"false\"", true), ("enable agent", "0", true), ("disable agent", "\"false\"", false),
            ("disable agent", "", false)
        ] as [(String, String?, Bool)])
    func theOperationWritesTheKey(op: String, enabled: String?, state: Bool) async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.agentText(enabled: enabled)])
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        let answer = try await fixture.harness.perform(op, ["id": Self.id])

        let action = state ? "Enabled" : "Disabled"
        #expect(answer.hasPrefix("\(action) the agent `\(Self.id)` in the user layer: "), "\(answer)")
        let document = FrontmatterDocument.split(text: try fixture.user.text(at: Self.path))
        let frontmatter = try #require(document.frontmatter.flatMap(AgentFrontmatter.decode))
        #expect(document.frontmatter?.contains("enabled: \(state)\n") == true)
        #expect(frontmatter.enablement == (state ? FrontmatterEnablement.enabled : .disabled))
        #expect(frontmatter.description == "Reviews code.")
        #expect(frontmatter.skills == ["kanban"])
        #expect(frontmatter.unknownFields == ["team": .string("core")])
        #expect(document.body == Self.body)
        #expect(fixture.registry.catalog().definition(named: Self.id)?.isEnabled == state)
        let end = try await fixture.cursor()
        try #require(end != start, "no change event")
        let event = try await ChangeEvent.first(after: start, of: try fixture.registry.agentsGraph())
        #expect(event.ids.changed == [Self.id])
        #expect(event.cursor == end)
    }

    @Test(
        "an agent that already has the state gets no write and no change",
        arguments: [
            ("enable agent", nil, "on"), ("enable agent", "true", "on"), ("disable agent", "false", "off")
        ] as [(String, String?, String)])
    func theSameStateWritesNothing(op: String, enabled: String?, state: String) async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.agentText(enabled: enabled)])
        defer { fixture.delete() }
        let before = try fixture.snapshot()
        let start = try await fixture.cursor()

        let answer = try await fixture.harness.perform(op, ["id": Self.id])

        #expect(answer == "The agent `\(Self.id)` is already \(state). No file changed.")
        #expect(try fixture.snapshot() == before)
        #expect(try await fixture.cursor() == start)
    }

    @Test(
        "a file that loads with a finding can go off and on",
        arguments: [
            "---\nenabled: true\n---\n",
            "---\nname: other\nmodel: \"\"\n---\nBody.\n"
        ])
    func aFindingDoesNotStopTheSwitch(text: String) async throws {
        let fixture = try await Fixture.make(user: [Self.path: text])
        defer { fixture.delete() }

        let disabled = try await fixture.harness.perform("disable agent", ["id": Self.id])
        let isOff = fixture.registry.catalog().definition(named: Self.id)?.isEnabled == false
        let enabled = try await fixture.harness.perform("enable agent", ["id": Self.id])

        #expect(isOff, "\(disabled)")
        #expect(fixture.registry.catalog().definition(named: Self.id)?.isEnabled == true, "\(enabled)")
    }

    // MARK: - The layer

    @Test("with a copy in the two layers, the project copy changes and the user copy stays")
    func theHighestLayerChanges() async throws {
        let text = Self.agentText()
        let fixture = try await Fixture.make(user: [Self.path: text], project: [Self.path: text])
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform("disable agent", ["id": Self.id])

        #expect(answer.hasPrefix("Disabled the agent `\(Self.id)` in the project layer: "), "\(answer)")
        #expect(try fixture.project.text(at: Self.path) != text)
        #expect(try fixture.user.text(at: Self.path) == text)
    }

    // MARK: - Correctives

    @Test("an agent that only a read-only layer holds gives the corrective", arguments: ["enable agent", "disable agent"])
    func aReadOnlyAgentIsRefused(op: String) async throws {
        let fixture = try await Fixture.make(defaults: [Self.path: Self.agentText()])
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.harness.perform(op, ["id": Self.id])

        #expect(answer == AgentWriterError.readOnly(Self.id).toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test("an id that no layer holds gives the corrective", arguments: ["enable agent", "disable agent"])
    func anUnknownAgentIsRefused(op: String) async throws {
        let fixture = try await Fixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.harness.perform(op, ["id": Self.id])

        #expect(answer == AgentWriterError.notFound(id: Self.id, layer: .user, existsIn: []).toolAnswer)
    }

    @Test(
        "a file that reads only with a value in quotes gives a corrective that names the line, and does not change",
        arguments: ["enable agent", "disable agent"])
    func aColonRetryFileIsRefused(op: String) async throws {
        let text = "---\nname: \(Self.id)\ndescription: Deploy: run the tests\nenabled: maybe\n---\nBody.\n"
        let fixture = try await Fixture.make(user: [Self.path: text])
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.harness.perform(op, ["id": Self.id])

        #expect(ToolErrorAnswer(answer)?.code == "UNEDITABLE_FILE", "\(answer)")
        #expect(
            ToolErrorAnswer(answer)?.correction?.hasPrefix(
                "The frontmatter of the AGENT.md of '\(Self.id)' cannot change line by line, thus no file changed: "
                    + "the line 'description: Deploy: run the tests' reads as YAML only with its value in double "
                    + "quotes. Write it as 'description: \"Deploy: run the tests\"'. To correct the file, use "
                    + "update(input: {id: \"\(Self.id)\", content: ...})") == true,
            "\(answer)")
        #expect(try fixture.snapshot() == before)
    }

    @Test("a frontmatter that is not a YAML mapping gives the corrective, and does not change", arguments: ["enable agent", "disable agent"])
    func aFrontmatterThatIsNotAMappingIsRefused(op: String) async throws {
        let fixture = try await Fixture.make(user: [Self.path: "---\n- one\n---\n\(Self.body)"])
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.harness.perform(op, ["id": Self.id])

        #expect(answer == AgentWriterError.unreadableFrontmatter(Self.id).toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    // MARK: - A file with no frontmatter

    @Test(
        "a file with no frontmatter gets the fences and the key, as an edit does",
        arguments: [("enable agent", true), ("disable agent", false)])
    func aFileWithNoFrontmatterGetsTheFences(op: String, state: Bool) async throws {
        let fixture = try await Fixture.make(user: [Self.path: Self.body])
        defer { fixture.delete() }

        _ = try await fixture.harness.perform(op, ["id": Self.id])

        #expect(try fixture.user.text(at: Self.path) == "---\nenabled: \(state)\n---\n\(Self.body)")
    }
}

/// An `agents` tool over a `defaults < user < project` stack in temporary
/// folders. The registry does not watch its layers.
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

    /// Makes the three layers with the files that a test gives, and a tool
    /// over a loaded registry of them.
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
        do {
            let harness = try await AgentsToolHarness.make(
                registry: AgentRegistry(
                    layers: [
                        DotfolderStack.Layer(source: .defaults, root: defaultsLayer.root), userLayer.userLayer,
                        projectLayer.layer
                    ],
                    watch: false))
            return Fixture(defaults: defaultsLayer, user: userLayer, project: projectLayer, harness: harness)
        } catch {
            for layer in [defaultsLayer, userLayer, projectLayer] {
                try? layer.delete()
            }
            throw error
        }
    }

    /// Reads each item of the three layers.
    ///
    /// - Returns: The contents of each item, by its path.
    /// - Throws: The error of the file system.
    func snapshot() throws -> [String: Data] {
        try TemporaryLayer.snapshot(of: [defaults, user, project])
    }

    /// Queries the root `cursor` of the `agents` endpoint of the registry.
    ///
    /// - Returns: The cursor of the newest change.
    /// - Throws: The fault of the endpoint.
    func cursor() async throws -> String {
        try await ChangeEvent.cursor(of: try registry.agentsGraph())
    }

    /// Removes the folders of the fixture.
    func delete() {
        try? harness.delete()
        for layer in [defaults, user, project] {
            try? layer.delete()
        }
    }
}
