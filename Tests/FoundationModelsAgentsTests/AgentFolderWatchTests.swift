import Foundation
@testable import FoundationModelsAgents
import DotfolderWatchTestSupport
import FoundationModelsExtras
import Testing

/// Pins the watch of the agent folder form of a local layer: with a
/// `watchService`, the registry watches each local layer root, thus a change
/// of `<root>/<id>/AGENT.md` gives a new catalog.
///
/// Each row gives the registry the service of a `GivenDotfolderEvents`,
/// changes the files, sends the change of the layer root itself, and waits on
/// `onReload` for the catalog that it expects.
@Suite("Agent folder watch")
struct AgentFolderWatchTests {
    @Test("the root of a root settings folder is watched: a new agent gives a new catalog")
    func newAgentInAWatchedAgentFolderGivesANewCatalog() async throws {
        let id = AgentFolderFixture.helperID
        let folder = try TemporaryLayer.makeEmpty()
        defer { try? folder.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [folder.userLayer], watchService: events.service)
        try await registry.load()
        let reloads = registry.onReload

        try folder.write(AgentFolderFixture.agentText(name: id), at: AgentFolderFixture.documentPath(of: id))
        events.sendChange(ofLayerRoot: folder.root, relativePaths: [AgentFolderFixture.documentPath(of: id)])

        let published = try #require(await reloads.first { $0.definition(named: id) != nil })
        #expect(published.definitions.map(\.id) == [id])
    }

    @Test("a placeholder that becomes the full AGENT.md gives a catalog with the agent")
    func placeholderThatBecomesTheDocumentGivesTheAgent() async throws {
        let id = AgentFolderFixture.helperID
        let placeholderPath = "\(id)/\(AgentFolderFixture.documentPlaceholderName)"
        let folder = try TemporaryLayer.make(holding: [placeholderPath: ""])
        defer { try? folder.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [folder.userLayer], watchService: events.service)
        let first = try await registry.loadedCatalog()
        let reloads = registry.onReload

        try folder.write(AgentFolderFixture.agentText(name: id), at: placeholderPath)
        try FileManager.default.moveItem(
            at: folder.root.appendingPathComponent(placeholderPath),
            to: folder.root.appendingPathComponent(AgentFolderFixture.documentPath(of: id)))
        events.sendChange(
            ofLayerRoot: folder.root, relativePaths: [placeholderPath, AgentFolderFixture.documentPath(of: id)])

        let published = try #require(await reloads.first { $0.definition(named: id) != nil })
        #expect(first.definition(named: id) == nil)
        #expect(published.diagnostics.isEmpty)
    }
}
