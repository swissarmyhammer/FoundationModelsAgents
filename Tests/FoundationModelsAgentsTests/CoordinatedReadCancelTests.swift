import DotfolderWatchTestSupport
import Foundation
@testable import FoundationModelsAgents
import Synchronization
import Testing

/// Pins the cancel path of the coordinated reads of a build: a read that a
/// file coordination holds ends on a cancel of the caller, the call throws
/// `CancellationError`, and the read is dropped. A test coordinator holds
/// each read until its `cancel()`, as a held `NSFileCoordinator` does.
///
/// No test hangs when the cancel path is missing: the cancellation handler of
/// the code runs in `cancel()` of its task, thus the test checks at once that
/// the code cancelled the coordinator, and then releases the read itself, so
/// that the call always ends. A test that waits for the read also ends when
/// the call ends with no read.
@Suite("The cancel of a coordinated read")
struct CoordinatedReadCancelTests {
    /// A coordinator that holds each access, once armed, until ``cancel()``
    /// or ``release()``, and then ends it with the error of a cancel, as
    /// `NSFileCoordinator` does. Before it is armed, it runs each access at
    /// once.
    // The invariant: `state` is a Mutex, `held` is a semaphore and `arrival` is a ScriptedGate, each
    // safe from any thread; the coordinator stores no other value.
    // swiftlint:disable:next no_unchecked_sendable
    final class HeldCoordinator: FileCoordinating, @unchecked Sendable {
        /// A held access waits on this gate, thus a test sees the arrival.
        let arrival = ScriptedGate()

        /// Ends the held access.
        private let held = DispatchSemaphore(value: 0)

        /// `true` when the coordinator holds each access, and `true` after a
        /// `cancel()` of the code under test.
        private let state: Mutex<(isArmed: Bool, wasCancelled: Bool)>

        /// Makes a coordinator.
        ///
        /// - Parameter isArmed: `true` to hold from the first access.
        init(isArmed: Bool = true) {
            state = Mutex((isArmed, false))
        }

        /// `true` after a `cancel()` of the code under test.
        var wasCancelled: Bool {
            state.withLock { $0.wasCancelled }
        }

        /// Holds each later access.
        func arm() {
            state.withLock { $0.isArmed = true }
        }

        /// Ends the held access as a cancel does, for a test that checked
        /// the state first.
        func release() {
            held.signal()
            arrival.open()
        }

        func coordinate(
            readingItemAt url: URL, options: NSFileCoordinator.ReadingOptions, error outError: NSErrorPointer,
            byAccessor reader: (URL) -> Void
        ) {
            access(url, outError, reader)
        }

        func coordinate(
            writingItemAt url: URL, options: NSFileCoordinator.WritingOptions, error outError: NSErrorPointer,
            byAccessor writer: (URL) -> Void
        ) {
            access(url, outError, writer)
        }

        func cancel() {
            state.withLock { $0.wasCancelled = true }
            release()
        }

        /// Runs the access at once, or, once armed, holds it until a cancel
        /// or a release, and gives the error of a cancel.
        ///
        /// - Parameters:
        ///   - url: The item.
        ///   - outError: The error of the access.
        ///   - accessor: The access.
        private func access(_ url: URL, _ outError: NSErrorPointer, _ accessor: (URL) -> Void) {
            guard state.withLock({ $0.isArmed }) else {
                accessor(url)
                return
            }
            let arrival = arrival
            Task { await arrival.waitThroughCancel() }
            held.wait()
            outError?.pointee = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
        }
    }

    /// A layer that holds one agent file, thus a build makes a coordinated
    /// read.
    ///
    /// - Returns: The layer. The test deletes it.
    /// - Throws: The error of the file system.
    private static func layerWithAnAgent() throws -> TemporaryLayer {
        try TemporaryLayer.make(holding: [
            AgentFolderFixture.documentPath(of: AgentFolderFixture.helperID):
                AgentFolderFixture.agentText(name: AgentFolderFixture.helperID)
        ])
    }

    /// Cancels `task` while `coordinator` holds its read, checks that the
    /// code cancelled the coordinator, and releases the read, so that the task
    /// always ends.
    ///
    /// - Parameters:
    ///   - task: The task of the call.
    ///   - coordinator: The coordinator that holds the read.
    /// - Returns: `true` when the read was held, `true` when the code
    ///   cancelled the coordinator, and the result of the call.
    private static func cancelHeldRead<Value: Sendable>(
        of task: Task<Value, any Error>, held coordinator: HeldCoordinator
    ) async -> (isHeld: Bool, wasCancelled: Bool, result: Result<Value, any Error>) {
        let isHeld = await coordinator.arrival.waitForArrival(orEndOf: task)
        task.cancel()
        let wasCancelled = coordinator.wasCancelled
        coordinator.release()
        return (isHeld, wasCancelled, await task.result)
    }

    @Test("a cancel ends a load whose coordinated read is held, with CancellationError, and no catalog is swapped in")
    func cancelEndsAHeldLoad() async throws {
        let layer = try Self.layerWithAnAgent()
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.userLayer], watchService: nil)
        let coordinator = HeldCoordinator()

        let load = FileCoordination.$makeCoordinator.withValue({ coordinator }) {
            Task { try await registry.load() }
        }
        let (isHeld, wasCancelled, result) = await Self.cancelHeldRead(of: load, held: coordinator)

        #expect(isHeld)
        #expect(wasCancelled)
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(!registry.isLoaded)
    }

    @Test("a cancel ends a root agent load whose coordinated read is held, with CancellationError")
    func cancelEndsAHeldRootAgentLoad() async throws {
        let folder = try TemporaryLayer.make(holding: [
            AgentDocumentPath.documentName: AgentFolderFixture.agentText(name: AgentFolderFixture.displayName)
        ])
        defer { try? folder.delete() }
        let coordinator = HeldCoordinator()

        let load = FileCoordination.$makeCoordinator.withValue({ coordinator }) {
            Task { try await AgentRegistry.loadRootAgent(in: folder.root) }
        }
        let (isHeld, wasCancelled, result) = await Self.cancelHeldRead(of: load, held: coordinator)

        #expect(isHeld)
        #expect(wasCancelled)
        #expect(throws: CancellationError.self) { try result.get() }
    }

    @Test("the stop of the watch ends a reload of a request that a coordinated read holds")
    func stopEndsAHeldRequestReload() async throws {
        let layer = try Self.layerWithAnAgent()
        defer { try? layer.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [layer.userLayer], watchService: events.service)
        let coordinator = HeldCoordinator(isArmed: false)
        // The request task keeps the task-local values of the load that starts it.
        try await FileCoordination.$makeCoordinator.withValue({ coordinator }) {
            try await registry.load()
        }
        coordinator.arm()

        events.sendChange(
            ofLayerRoot: layer.root, relativePaths: [AgentFolderFixture.documentPath(of: AgentFolderFixture.helperID)])
        await coordinator.arrival.waitForArrival()
        // The stop cancels the request task at its start, before it waits. The cancel of the stop
        // itself ends its wait (TaskEndWait), thus the test ends also when the read is not cancelled.
        let stop = Task { await registry.stopWatching() }
        stop.cancel()
        await stop.value

        #expect(coordinator.wasCancelled)
        coordinator.release()
    }
}
