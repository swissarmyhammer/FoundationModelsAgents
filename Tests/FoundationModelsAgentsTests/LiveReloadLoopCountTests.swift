import DotfolderWatchTestSupport
import Foundation
@_spi(Testing) @testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the count of the live reload loops, which the exit test of a host
/// reads through `AgentRegistry.liveReloadLoopCount`: a loop that starts to
/// follow or to watch adds one, and its stop or its release removes that one,
/// one time only.
///
/// Tests that run in parallel share the process-wide count. Thus each test
/// that needs an exact value gives its loops a counter of its own
/// (``LiveReloadLoopCounter/current``). The one test of the process-wide
/// count asserts only what the other tests cannot change.
@Suite("The count of the live reload loops")
struct LiveReloadLoopCountTests {
    /// The count of the registries of a test with more than one registry.
    private static let registryCount = 3

    /// Runs `body` with a new counter as the counter of each loop that
    /// `body` makes.
    ///
    /// - Parameter body: The test, which gets the new counter.
    /// - Throws: The error of `body`.
    private static func withOwnCounter(_ body: (LiveReloadLoopCounter) async throws -> Void) async rethrows {
        let counter = LiveReloadLoopCounter()
        try await LiveReloadLoopCounter.$current.withValue(counter) {
            try await body(counter)
        }
    }

    /// Makes a registry over no layer with no watch service, and loads it.
    /// Its loop follows the changes.
    ///
    /// - Returns: The registry.
    /// - Throws: The error of the load.
    private static func loadedRegistry() async throws -> AgentRegistry {
        let registry = AgentRegistry(layers: [], watchService: nil)
        try await registry.load()
        return registry
    }

    @Test("N registries that load add N, and their stop removes N")
    func stopOfEachRegistryRemovesItsLoop() async throws {
        try await Self.withOwnCounter { counter in
            var registries: [AgentRegistry] = []
            for _ in 0..<Self.registryCount {
                registries.append(try await Self.loadedRegistry())
            }
            let open = counter.count

            for registry in registries {
                await registry.stopWatching()
            }

            #expect(open == Self.registryCount)
            #expect(counter.count == 0)
        }
    }

    @Test("a registry with a watch that is released with no stop removes its loop")
    func releaseWithNoStopRemovesTheLoop() async throws {
        let folder = try TemporaryLayer.makeEmpty()
        defer { try? folder.delete() }
        let events = GivenDotfolderEvents()
        try await Self.withOwnCounter { counter in
            var registry: AgentRegistry? = AgentRegistry(layers: [folder.userLayer], watchService: events.service)
            try await registry?.load()
            let open = counter.count

            registry = nil

            #expect(open == 1)
            #expect(counter.count == 0)
        }
    }

    @Test("a second stop and the release after a stop remove nothing more")
    func stopAndReleaseRemoveOneLoopOneTime() async throws {
        try await Self.withOwnCounter { counter in
            let kept = try await Self.loadedRegistry()
            var stopped: AgentRegistry? = try await Self.loadedRegistry()

            await stopped?.stopWatching()
            await stopped?.stopWatching()
            stopped = nil

            #expect(counter.count == 1)
            await kept.stopWatching()
        }
    }

    @Test("a second load adds no second loop")
    func secondLoadAddsNothing() async throws {
        try await Self.withOwnCounter { counter in
            let registry = try await Self.loadedRegistry()

            try await registry.load()

            #expect(counter.count == 1)
            await registry.stopWatching()
        }
    }

    @Test("a loop that only watches adds one, and its stop removes it")
    func watchWithNoFollowAddsTheLoop() async throws {
        let folder = try TemporaryLayer.makeEmpty()
        defer { try? folder.delete() }
        let events = GivenDotfolderEvents()
        await Self.withOwnCounter { counter in
            let loop = AgentReloadLoop()

            await loop.watch(
                layers: [folder.userLayer], service: events.service,
                conflictVersions: FileVersionConflictSource())
            let open = counter.count
            await loop.stop()

            #expect(open == 1)
            #expect(counter.count == 0)
        }
    }

    @Test("a registry that is stopped before its load adds no loop")
    func loadAfterStopAddsNothing() async throws {
        try await Self.withOwnCounter { counter in
            let registry = AgentRegistry(layers: [], watchService: nil)

            await registry.stopWatching()
            try await registry.load()

            #expect(counter.count == 0)
        }
    }

    @Test("the process-wide count holds the loop of a registry that follows")
    func processCountHoldsALiveLoop() async throws {
        let registry = try await Self.loadedRegistry()

        // Other tests can add loops. They cannot remove the loop of this registry.
        #expect(AgentRegistry.liveReloadLoopCount >= 1)
        await registry.stopWatching()
    }
}
