import Foundation
@testable import FoundationModelsAgents
import DotfolderWatchTestSupport
import FoundationModelsExtras
import Marketplace
import Testing

/// Pins the reload part of layer 2 on `AgentRegistry`.
///
/// Each row works on a `TemporaryLayer`. A watch row gives the registry the
/// service of a `GivenDotfolderEvents`, changes the files, and then sends the
/// change of the layer root itself. Thus no row waits for an event of the
/// operating system. It waits on `onReload` for the catalog that it expects.
/// A row that calls `load()` or `reload()` itself releases the registry
/// before it reads `onReload`, thus the read does not wait (see
/// ``releasingRegistry(over:watchService:after:)``).
@Suite("Agent registry reload")
struct AgentRegistryReloadTests {
    /// The id of the agent that a row adds, changes, or removes.
    private static let agentID = "live-agent"

    /// The path of the document of `agentID`, relative to a layer root.
    private static let agentPath = filePath(of: agentID)

    /// The description of the first version of the agent file.
    private static let firstDescription = "The first version."

    /// The description of the changed version of the agent file.
    private static let changedDescription = "The changed version."

    /// The count of the writes of one burst.
    private static let burstWriteCount = 5

    /// The ids of the agents that a burst adds, one for each write.
    private static let burstAgentIDs = (Int.zero..<burstWriteCount).map { "burst-agent-\($0)" }

    /// The id of the agent that marks the end of the read after a burst.
    private static let markerID = "marker-agent"

    /// The count of the writes of the first half of a burst.
    private static let firstHalfWriteCount = 2

    /// The count of the `layerUpdates` streams that one registry takes.
    private static let subscriptionsOfOneRegistry = 1

    /// The marketplace provenance of the layer of `SignalingMarketplaceProvider`.
    private static let provenance = MarketplaceProvenance(id: "signal-market", url: "file:///signal-market")

    @Test("load() publishes its catalog on onReload")
    func loadPublishesItsCatalog() async throws {
        let layer = try Self.layerWithAgent()
        defer { try? layer.delete() }

        let reloads = try await Self.releasingRegistry(over: layer) { registry in
            let reloads = registry.onReload
            try await registry.load()
            return reloads
        }

        let published = try #require(await reloads.first { _ in true })
        #expect(published.definitions.map(\.id) == [Self.agentID])
    }

    @Test("reload() publishes the new catalog on onReload")
    func reloadPublishesTheNewCatalog() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }

        let reloads = try await Self.releasingRegistry(over: layer) { registry in
            try await registry.load()
            let reloads = registry.onReload
            try layer.write(Self.agentText(description: Self.firstDescription), at: Self.agentPath)
            try await registry.reload()
            return reloads
        }

        let published = try #require(await reloads.first { _ in true })
        #expect(published.definitions.map(\.id) == [Self.agentID])
    }

    @Test("two readers of onReload each get the catalog")
    func twoReadersEachGetTheCatalog() async throws {
        let layer = try Self.layerWithAgent()
        defer { try? layer.delete() }

        let (first, second) = try await Self.releasingRegistry(over: layer) { registry in
            let readers = (registry.onReload, registry.onReload)
            try await registry.load()
            return readers
        }

        #expect(try #require(await first.first { _ in true }).definitions.map(\.id) == [Self.agentID])
        #expect(try #require(await second.first { _ in true }).definitions.map(\.id) == [Self.agentID])
    }

    @Test("init takes no layerUpdates stream, and load() and reload() take one together")
    func loadTakesTheLayerUpdatesStreamOneTime() async throws {
        let market = try TemporaryLayer.makeEmpty()
        defer { try? market.delete() }
        let provider = SignalingMarketplaceProvider(layers: [Self.marketplaceLayer(at: market.root)])

        let registry = AgentRegistry(marketplaces: provider, stack: DotfolderStack(layers: []), watchService: nil)

        #expect(provider.subscriptionCount == .zero)
        try await registry.load()
        try await registry.reload()
        #expect(provider.subscriptionCount == Self.subscriptionsOfOneRegistry)
    }

    @Test("a layerUpdates value gives a new catalog on onReload")
    func layerUpdateGivesANewCatalog() async throws {
        let market = try TemporaryLayer.makeEmpty()
        defer { try? market.delete() }
        let provider = SignalingMarketplaceProvider(layers: [Self.marketplaceLayer(at: market.root)])
        let registry = AgentRegistry(marketplaces: provider, stack: DotfolderStack(layers: []), watchService: nil)
        try await registry.load()
        let reloads = registry.onReload

        try market.write(Self.agentText(description: Self.firstDescription), at: Self.agentPath)
        provider.signal()

        let published = try #require(await reloads.first { _ in true })
        let definition = try #require(published.definition(named: Self.agentID))
        #expect(definition.marketplace == Self.provenance)
        #expect(registry.catalog().definition(named: Self.agentID) != nil)
    }

    @Test("the add of a watched file gives a new catalog")
    func addOfAWatchedFileGivesANewCatalog() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [layer.layer], watchService: events.service)
        try await registry.load()
        let reloads = registry.onReload

        try layer.write(Self.agentText(description: Self.firstDescription), at: Self.agentPath)
        events.sendChange(ofLayerRoot: layer.root, relativePaths: [Self.agentPath])

        let published = try #require(await reloads.first { $0.definition(named: Self.agentID) != nil })
        #expect(published.definitions.map(\.id) == [Self.agentID])
    }

    @Test("the change of a watched file gives a new catalog")
    func changeOfAWatchedFileGivesANewCatalog() async throws {
        let layer = try Self.layerWithAgent()
        defer { try? layer.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [layer.layer], watchService: events.service)
        try await registry.load()
        let reloads = registry.onReload

        try layer.write(Self.agentText(description: Self.changedDescription), at: Self.agentPath)
        events.sendChange(ofLayerRoot: layer.root, relativePaths: [Self.agentPath])

        let published = try #require(
            await reloads.first { Self.description(in: $0) == Self.changedDescription })
        #expect(published.definitions.map(\.id) == [Self.agentID])
    }

    @Test("the remove of a watched file gives a new catalog")
    func removeOfAWatchedFileGivesANewCatalog() async throws {
        let layer = try Self.layerWithAgent()
        defer { try? layer.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [layer.layer], watchService: events.service)
        try await registry.load()
        let reloads = registry.onReload

        try layer.remove(Self.agentPath)
        events.sendChange(ofLayerRoot: layer.root, relativePaths: [Self.agentPath])

        let published = try #require(await reloads.first { _ in true })
        #expect(published.definitions.isEmpty)
        #expect(registry.catalog().definitions.isEmpty)
    }

    /// The test sends one change for each half of the burst. When
    /// `splitsTheBurst` is `true`, the test writes the first half, sends its
    /// change, waits on `onReload` for the catalog of the watch that holds the
    /// first half, and then writes the second half. Thus the catalog of the
    /// first change fixes the order.
    @Test(
        """
        a burst of writes ends with the last state, and no catalog with an older state comes after it, \
        also when a watched change comes between the two halves of the burst
        """,
        arguments: [false, true])
    func burstOfWritesEndsWithTheLastState(splitsTheBurst: Bool) async throws {
        let layer = try Self.layerWithAgent()
        defer { try? layer.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [layer.layer], watchService: events.service)
        try await registry.load()
        let reloads = registry.onReload
        let firstHalf = Self.burstAgentIDs.prefix(Self.firstHalfWriteCount)
        let firstHalfLastID = try #require(firstHalf.last)
        let lastID = try #require(Self.burstAgentIDs.last)
        let fullIDs = ([Self.agentID] + Self.burstAgentIDs).sorted()

        try Self.writeBurst(of: firstHalf, in: layer)
        events.sendChange(ofLayerRoot: layer.root, relativePaths: firstHalf.map(Self.filePath(of:)))
        if splitsTheBurst {
            _ = try #require(await reloads.first { $0.definition(named: firstHalfLastID) != nil })
        }
        let secondHalf = Self.burstAgentIDs.dropFirst(Self.firstHalfWriteCount)
        try Self.writeBurst(of: secondHalf, in: layer)
        events.sendChange(ofLayerRoot: layer.root, relativePaths: secondHalf.map(Self.filePath(of:)))

        let published = try #require(await reloads.first { $0.definition(named: lastID) != nil })
        let later = try await Self.catalogsBeforeMarker(on: reloads, of: registry, in: layer)
        #expect(published.definitions.map(\.id) == fullIDs)
        #expect(Self.description(in: published) == lastID)
        #expect(later.map { $0.definitions.map(\.id) } == Array(repeating: fullIDs, count: later.count))
        #expect(later.map { Self.description(in: $0) } == Array(repeating: Optional(lastID), count: later.count))
        #expect(Self.description(in: registry.catalog()) == lastID)
    }

    @Test("the release of the registry finishes onReload")
    func releaseOfTheRegistryFinishesOnReload() async throws {
        let layer = try Self.layerWithAgent()
        defer { try? layer.delete() }

        let events = GivenDotfolderEvents()
        let reloads = try await Self.releasingRegistry(over: layer, watchService: events.service) { registry in
            try await registry.load()
            return registry.onReload
        }

        var iterator = reloads.makeAsyncIterator()
        #expect(await iterator.next() == nil)
    }

    /// Makes a registry over `layer`, runs `steps` on it, and then releases
    /// it. The release finishes each `onReload` stream of the registry.
    ///
    /// A read of a finished stream gives each catalog that the stream got
    /// before the release, and then ends. `load()` and `reload()` publish
    /// their catalog before they return. Thus a row that calls them in
    /// `steps` reads its catalogs after this call, and the read does not
    /// wait for a catalog that a failed build did not publish.
    ///
    /// - Parameters:
    ///   - layer: The layer of the registry.
    ///   - watchService: The watch service of the registry, or `nil` for no
    ///     watch. The default is `nil`.
    ///   - steps: The steps of the row on the registry. They give the
    ///     `onReload` streams that the row reads. Only this call keeps the
    ///     registry.
    /// - Returns: The value that `steps` gave.
    /// - Throws: The error of `steps`.
    private static func releasingRegistry<Streams>(
        over layer: TemporaryLayer, watchService: DotfolderWatchService? = nil,
        after steps: (AgentRegistry) async throws -> Streams
    ) async throws -> Streams {
        try await steps(AgentRegistry(layers: [layer.layer], watchService: watchService))
    }

    /// Writes one part of a burst. For each id, it writes a new description
    /// of the agent `agentID`, and then a new agent file named by the id.
    ///
    /// - Parameters:
    ///   - ids: The ids of the new agents, in the order of the writes.
    ///   - layer: The layer to write in.
    /// - Throws: The error of the file system.
    private static func writeBurst(of ids: some Sequence<String>, in layer: TemporaryLayer) throws {
        for id in ids {
            try layer.write(agentText(description: id), at: agentPath)
            try layer.write(agentText(named: id, description: id), at: filePath(of: id))
        }
    }

    /// Adds the agent `markerID`, reloads the registry, and gives each
    /// catalog that `reloads` gets before the first catalog with the marker.
    ///
    /// The marker gives the read a known end, thus the read has no time
    /// limit. `reload()` publishes a catalog with the marker before it
    /// returns. When a build of a watched change starts after the write and publishes
    /// first, its catalog also holds the marker.
    ///
    /// - Parameters:
    ///   - reloads: An `onReload` stream of `registry`.
    ///   - registry: The registry to reload.
    ///   - layer: The layer of the registry.
    /// - Returns: The catalogs before the first catalog with the marker, in
    ///   the order of `reloads`.
    /// - Throws: The error of the file system, or the error of `reload()`.
    private static func catalogsBeforeMarker(
        on reloads: AsyncStream<AgentCatalog>, of registry: AgentRegistry, in layer: TemporaryLayer
    ) async throws -> [AgentCatalog] {
        try layer.write(agentText(named: markerID, description: markerID), at: filePath(of: markerID))
        try await registry.reload()
        return await reloads
            .prefix { $0.definition(named: markerID) == nil }
            .reduce(into: []) { catalogs, catalog in catalogs.append(catalog) }
    }

    /// The path of the document of the agent `id`, relative to a layer root.
    ///
    /// - Parameter id: The name of the agent.
    /// - Returns: The path.
    private static func filePath(of id: String) -> String {
        AgentDocumentPath.of(id)
    }

    /// Makes a layer that holds the first version of the agent file.
    ///
    /// - Returns: The new layer.
    /// - Throws: The error of the file system.
    private static func layerWithAgent() throws -> TemporaryLayer {
        let layer = try TemporaryLayer.makeEmpty()
        try layer.write(agentText(description: firstDescription), at: agentPath)
        return layer
    }

    /// A marketplace layer over `root` with the provenance of the rows.
    ///
    /// - Parameter root: The root of the layer.
    /// - Returns: The layer. The watch does not watch it.
    private static func marketplaceLayer(at root: URL) -> MarketplaceLayer {
        MarketplaceLayer(layer: DotfolderStack.Layer(source: .marketplace, root: root), provenance: provenance)
    }

    /// The description of the agent `agentID` in `catalog`.
    ///
    /// - Parameter catalog: The catalog.
    /// - Returns: The description, or `nil` when the catalog does not hold
    ///   the agent.
    private static func description(in catalog: AgentCatalog) -> String? {
        catalog.definition(named: agentID)?.description
    }

    /// A valid agent file.
    ///
    /// - Parameters:
    ///   - id: The name of the agent. The default is `agentID`.
    ///   - description: The description of the agent.
    /// - Returns: The text of the file.
    private static func agentText(named id: String = agentID, description: String) -> String {
        AgentFolderFixture.agentText(name: id, description: description)
    }
}
