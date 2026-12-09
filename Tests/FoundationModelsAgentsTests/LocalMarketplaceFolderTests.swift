import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Marketplace
import MarketplaceFixtures
import Testing

/// Pins the agents of a marketplace that is a local folder.
///
/// With no `path`, the skills are in `<folder>/skills` and the agents are in
/// `<folder>/agents`. With a `path`, the two are in the folder of the `path`.
@Suite("Local marketplace folder")
struct LocalMarketplaceFolderTests {
    /// The agent in `<folder>/agents`.
    private static let agent = "folder-agent"

    /// The agent in `<folder>/skills/agents`, which no build reads.
    private static let skillsAgent = "skills-agent"

    /// The folder that the `path` of a source names.
    private static let pathName = "library"

    /// The text of the partial of the folder.
    private static let partialText = "Obey the rules of the folder."

    /// The prompt of the run.
    private static let prompt = "Do the task."

    /// The final message of the run.
    private static let finalText = "The task is done."

    /// Makes a folder with one agent that includes a partial.
    ///
    /// - Parameter base: The folder of the marketplace, relative to the new
    ///   folder: empty, or a path that ends with `/`.
    /// - Returns: The folder. The test deletes it.
    /// - Throws: The error of the file system.
    private static func makeFolder(base: String = "") throws -> TemporaryLayer {
        try TemporaryLayer.make(holding: [
            base + AgentDocumentPath.of(agent): AgentFolderFixture.includingAgentText(name: agent),
            base + AgentFolderFixture.partialPath(in: nil): partialText
        ])
    }

    /// Makes a registry over a store with one local folder source.
    ///
    /// - Parameters:
    ///   - folder: The folder.
    ///   - path: The `path` of the source, or `nil` for none.
    ///   - conflictVersions: A source that records the watched roots, or
    ///     `nil` for no watch.
    /// - Returns: The registry. It is not loaded.
    /// - Throws: The error of the store fixture.
    private static func registry(
        over folder: TemporaryLayer, path: String? = nil, recordingRootsIn conflictVersions: FakeConflictSource? = nil
    ) throws -> AgentRegistry {
        let fixture = try MarketplaceStoreFixture(
            sources: [MarketplaceSource("file://\(folder.root.path)", path: path)])
        return AgentRegistry(
            marketplaces: fixture.store, stack: DotfolderStack(layers: []), watch: conflictVersions != nil,
            conflictVersions: conflictVersions ?? FakeConflictSource())
    }

    @Test("with no path, an agent in <folder>/agents is listed and shown, and it runs")
    func agentOfTheFolderIsListedShownAndRuns() async throws {
        let folder = try Self.makeFolder()
        defer { try? folder.delete() }
        let registry = try Self.registry(over: folder)
        try await registry.load()
        let harness = try await AgentsToolHarness.make(
            script: ScriptedAgentScript([ScriptedAgentPlay(key: Self.prompt, steps: [.finalText(Self.finalText)])]),
            registry: registry)
        defer { try? harness.delete() }

        let listed = try await harness.perform("list agents")
        let shown = try await harness.perform("show agent", ["id": Self.agent])
        _ = try await harness.call("start agent", ["name": Self.agent, "prompt": Self.prompt])
        let run = try #require(await harness.runner.runs(caller: nil).first)

        #expect(listed.contains(Self.agent))
        #expect(shown.contains(Self.agent))
        #expect(try await run.result() == Self.finalText)
    }

    @Test("an agent of a local folder uses the partials beside agents", arguments: [nil, pathName] as [String?])
    func agentUsesThePartialsOfTheFolder(path: String?) async throws {
        let folder = try Self.makeFolder(base: path.map { "\($0)/" } ?? "")
        defer { try? folder.delete() }
        let registry = try Self.registry(over: folder, path: path)
        let definition = try #require(try await registry.loadedCatalog().definition(named: Self.agent))

        let body = try AgentBodyRenderer(registry: registry).render(definition, prompt: Self.prompt)

        #expect(body.contains(Self.partialText))
    }

    @Test("with no path, an agent in <folder>/skills/agents is not in the catalog")
    func agentUnderSkillsIsNotServed() async throws {
        let folder = try Self.makeFolder()
        defer { try? folder.delete() }
        try folder.write(
            AgentFolderFixture.agentText(name: Self.skillsAgent, body: AgentFolderFixture.body),
            at: "skills/\(AgentDocumentPath.of(Self.skillsAgent))")

        let catalog = try await Self.registry(over: folder).loadedCatalog()

        #expect(catalog.definitions.map(\.id) == [Self.agent])
    }

    @Test(
        "the registry watches agents and _partials, thus a change in .git gives no reload",
        arguments: [nil, pathName] as [String?])
    func watchOfTheFolderHasNoGitFolder(path: String?) async throws {
        let base = path.map { "\($0)/" } ?? ""
        let folder = try Self.makeFolder(base: base)
        defer { try? folder.delete() }
        try folder.write("ref: refs/heads/main\n", at: "\(base).git/HEAD")
        let recorder = FakeConflictSource()
        let registry = try Self.registry(over: folder, path: path, recordingRootsIn: recorder)

        try await registry.load()
        await registry.stopWatching()

        let expected = ["agents", AgentFolderFixture.partialsFolderName].map { name in
            folder.root.appendingPathComponent(base + name, isDirectory: true).canonicalPath
        }
        #expect(recorder.followedRoots.map { $0.map(\.canonicalPath) } == [expected])
    }

    @Test("with no path, a new agent in <folder>/agents gives a new catalog")
    func newAgentOfTheFolderGivesAReload() async throws {
        let added = "added-agent"
        let folder = try Self.makeFolder()
        defer { try? folder.delete() }
        let registry = try Self.registry(over: folder, recordingRootsIn: FakeConflictSource())
        try await registry.load()
        let reloads = registry.onReload

        try folder.write(
            AgentFolderFixture.agentText(name: added, body: AgentFolderFixture.body), at: AgentDocumentPath.of(added))
        let catalog = await reloads.first { $0.definition(named: added) != nil }

        #expect(catalog != nil)
    }
}
