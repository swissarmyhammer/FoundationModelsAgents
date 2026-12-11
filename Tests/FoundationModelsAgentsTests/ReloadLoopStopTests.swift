import DotfolderWatchTestSupport
import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins that `stop()` of the reload loop of a registry ends: when the loop
/// never started, when its request task ended, and when the task of the
/// caller is cancelled while a reload holds the request task. A host quits,
/// or closes a project, through this stop (`AgentRegistry.stopWatching()`).
@Suite("The stop of the reload loop")
struct ReloadLoopStopTests {
    /// A loop that follows `registry`, with the given work of a request, and
    /// the stream that gives the loop its requests.
    ///
    /// - Parameter reload: The work of one request.
    /// - Returns: The loop, the continuation of its requests, and the
    ///   registry, which the test keeps while it uses the loop.
    private static func followingLoop(
        reload: @escaping AgentReloadLoop.Reload
    ) -> (loop: AgentReloadLoop, requests: AsyncStream<Void>.Continuation, registry: AgentRegistry) {
        let loop = AgentReloadLoop(reload: reload)
        let registry = AgentRegistry(layers: [], watchService: nil)
        let (updates, requests) = AsyncStream<Void>.makeStream()
        loop.follow(registry: registry) { updates }
        return (loop, requests, registry)
    }

    @Test("a stop of a loop that never started ends")
    func stopOfALoopThatNeverStartedEnds() async {
        let loop = AgentReloadLoop()

        await loop.stop()

        #expect(!loop.isWatching)
    }

    @Test("a stop of a loop whose request task ended ends")
    func stopOfAnEndedLoopEnds() async throws {
        let gate = ScriptedGate()
        let (loop, requests, registry) = Self.followingLoop { _ in
            gate.open()
            return false
        }
        requests.yield()
        try await gate.wait()

        await loop.stop()

        withExtendedLifetime(registry) {}
        #expect(!loop.isWatching)
    }

    /// The stop cancels the request task at its start, thus the held reload gets the signal of a
    /// cancel; then the test releases the reload, and the stop ends in each case. That the stop
    /// also returns on a cancel of its caller with no release (``TaskEndWait``) cannot fail without
    /// a hang: a check that does not wait races with the start of the stop. Its red proof is a
    /// sampled hang of the old `await requestTask.value`.
    @Test("a stop cancels a reload that ignores the cancel, and ends when the reload ends")
    func stopCancelsAHeldReload() async {
        let held = ScriptedGate()
        let (loop, requests, registry) = Self.followingLoop { _ in
            await held.waitThroughCancel()
            return true
        }
        requests.yield()
        await held.waitForArrival()

        let stop = Task { await loop.stop() }
        stop.cancel()
        await held.waitForCancel()
        held.open()
        await stop.value

        withExtendedLifetime(registry) {}
        #expect(!loop.isWatching)
    }

    /// The count of the file presenters of the process that present `root`.
    ///
    /// - Parameter root: The root.
    /// - Returns: The count.
    private static func presenters(of root: URL) -> Int {
        NSFileCoordinator.filePresenters.filter { presenter in
            presenter.presentedItemURL?.standardizedFileURL.path == root.standardizedFileURL.path
        }.count
    }

    @Test("an open of N registries over one root adds one presenter each, and their stop removes each one")
    func presentersLeaveAtTheStop() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        let events = GivenDotfolderEvents()
        let before = Self.presenters(of: layer.root)
        var registries: [AgentRegistry] = []

        for _ in 0..<Self.registryCount {
            let registry = AgentRegistry(layers: [layer.userLayer], watchService: events.service)
            try await registry.load()
            registries.append(registry)
        }
        let open = Self.presenters(of: layer.root)
        for registry in registries {
            await registry.stopWatching()
        }

        #expect(open == before + Self.registryCount)
        #expect(Self.presenters(of: layer.root) == before)
    }

    /// The count of the registries of the presenter test.
    private static let registryCount = 3
}
