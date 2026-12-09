import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the read of the tags of an agent (`docs/SHARED-SURFACES.md` of
/// FoundationModelsExtras, section "Tags"): the top-level key `tags` of the
/// `AGENT.md`, the facts file `agents.facts.yaml` of the user layer, and the
/// diagnostics of the two.
@Suite("Agent tags in the catalog")
struct AgentTagsCatalogTests {
    /// The id of the agent of each test.
    private static let id = "reviewer"

    /// The text of an agent with more frontmatter lines.
    ///
    /// - Parameter lines: The lines after `name` and `description`.
    /// - Returns: The text of the `AGENT.md`.
    private static func text(_ lines: String...) -> String {
        (["---", "name: \(id)", "description: Reviews."] + lines + ["---", "Review."]).joined(separator: "\n")
    }

    /// The path of the facts file of the agents in a layer.
    private static let factsPath = "agents.facts.yaml"

    /// Loads a catalog of one user layer and one project layer.
    ///
    /// - Parameters:
    ///   - user: The files of the user layer, by path.
    ///   - project: The files of the project layer, by path.
    /// - Returns: The catalog.
    /// - Throws: The error of the file system or of the load.
    private static func catalog(
        user: [String: String], project: [String: String] = [:]
    ) async throws -> AgentCatalog {
        let userLayer = try TemporaryLayer.make(holding: user)
        let projectLayer = try TemporaryLayer.make(holding: project)
        defer {
            try? userLayer.delete()
            try? projectLayer.delete()
        }
        let registry = AgentRegistry(layers: [userLayer.userLayer, projectLayer.layer], watchService: nil)
        try await registry.load()
        return registry.catalog()
    }

    /// Gives the codes of the diagnostics of a catalog.
    ///
    /// - Parameter catalog: The catalog.
    /// - Returns: The raw values of the codes, in order.
    private static func codes(in catalog: AgentCatalog) -> [String] {
        catalog.diagnostics.map(\.code.rawValue)
    }

    @Test("the key tags is a known key: it gives no UNKNOWN_KEY")
    func tagsIsAKnownKey() async throws {
        let catalog = try await Self.catalog(user: [AgentFolderFixture.documentPath(of: Self.id): Self.text("tags: [a, b]")])

        #expect(!Self.codes(in: catalog).contains(AgentDiagnostic.Code.unknownKey.rawValue))
    }

    @Test("the tags of an agent are the tags of its key tags")
    func fileTagsAreTheTags() async throws {
        let catalog = try await Self.catalog(user: [AgentFolderFixture.documentPath(of: Self.id): Self.text("tags: [a, b]")])

        #expect(catalog.tags(of: Self.id) == ["a", "b"])
    }

    @Test("one text in the key tags is one tag, with the advisory INVALID_TAGS")
    func scalarTagsGiveAnAdvisory() async throws {
        let catalog = try await Self.catalog(user: [AgentFolderFixture.documentPath(of: Self.id): Self.text("tags: git")])

        let advisory = catalog.diagnostics.first { $0.code.rawValue == CatalogTags.Code.invalidTags }
        #expect(catalog.tags(of: Self.id) == ["git"])
        #expect(advisory?.severity == .advisory)
    }

    @Test("tags under metadata count, with the advisory INVALID_TAGS that says to move them")
    func nestedTagsGiveAnAdvisory() async throws {
        let catalog = try await Self.catalog(
            user: [AgentFolderFixture.documentPath(of: Self.id): Self.text("metadata:", "  tags: [old]")])

        let messages = catalog.diagnostics.filter { $0.code.rawValue == CatalogTags.Code.invalidTags }.map(\.message)
        #expect(catalog.tags(of: Self.id) == ["old"])
        #expect(messages.contains { $0.contains("Move them to the top-level key tags.") })
    }

    @Test("the tags of the facts entry come after the tags of the file, once by key")
    func factsTagsAreEffective() async throws {
        let catalog = try await Self.catalog(user: [
            AgentFolderFixture.documentPath(of: Self.id): Self.text("tags: [a]"),
            Self.factsPath: "\(Self.id):\n  tags: [A, b]\n"
        ])

        #expect(catalog.tags(of: Self.id) == ["a", "b"])
    }

    @Test("a facts entry of an id that is no agent gives FACTS_ORPHAN")
    func orphanFactsEntry() async throws {
        let catalog = try await Self.catalog(user: [
            AgentFolderFixture.documentPath(of: Self.id): Self.text(),
            Self.factsPath: "gone:\n  tags: [a]\n"
        ])

        let orphan = catalog.diagnostics.first { $0.code.rawValue == CatalogTags.Code.factsOrphan }
        #expect(orphan?.agent == "gone")
    }

    @Test("the facts enabled of a writable agent gives IGNORED_FACTS_ENABLED, and the file holds enabled")
    func ignoredFactsEnabled() async throws {
        let catalog = try await Self.catalog(user: [
            AgentFolderFixture.documentPath(of: Self.id): Self.text(),
            Self.factsPath: "\(Self.id):\n  enabled: false\n"
        ])

        let ignored = catalog.diagnostics.first { $0.code.rawValue == CatalogTags.Code.ignoredFactsEnabled }
        #expect(ignored?.agent == Self.id)
        #expect(catalog.definition(named: Self.id)?.isEnabled == true)
    }

    @Test("each code of the tags is the shared code of Extras")
    func codesAreShared() {
        #expect(
            [AgentDiagnostic.Code.invalidTags, .ignoredFactsEnabled, .factsOrphan, .factsInvalid].map(\.rawValue)
                == [
                    CatalogTags.Code.invalidTags, CatalogTags.Code.ignoredFactsEnabled, CatalogTags.Code.factsOrphan,
                    CatalogTags.Code.factsInvalid
                ])
    }

    @Test("a change of the facts entry alone changes the id in the change feed")
    func factsChangeIsAChange() async throws {
        let user = try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: Self.id): Self.text("tags: [a]"),
            Self.factsPath: "\(Self.id):\n  tags: [b]\n"
        ])
        defer { try? user.delete() }
        let registry = AgentRegistry(layers: [user.userLayer], watchService: nil)
        try await registry.load()
        let before = registry.catalog()

        try user.write("\(Self.id):\n  tags: [b, a]\n", at: Self.factsPath)
        try await registry.reload()

        #expect(AgentCatalogChanges.change(from: before, to: registry.catalog())?.changed == [Self.id])
    }

    @Test("the endpoint gives the effective tags of an agent")
    func endpointGivesTags() async throws {
        let user = try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: Self.id): Self.text("tags: [a]"),
            Self.factsPath: "\(Self.id):\n  tags: [b]\n"
        ])
        defer { try? user.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [user.userLayer])

        let agent = try await fixture.run("{ agent(id: \"\(Self.id)\") { tags } }").object("agent")

        #expect(agent["tags"] as? [String] == ["a", "b"])
    }

    @Test("a search of a tag of the facts entry finds the agent")
    func searchFindsFactsTag() async throws {
        let user = try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: Self.id): Self.text(),
            Self.factsPath: "\(Self.id):\n  tags: [urgent]\n"
        ])
        defer { try? user.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [user.userLayer])

        let items = try await fixture.run("{ agents(filter: \"#urgent\") { items { id } } }").pageItems("agents")

        #expect(items.compactMap { $0["id"] as? String } == [Self.id])
    }
}
