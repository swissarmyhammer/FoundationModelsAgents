import Foundation
import FoundationModelsSkills
import Synchronization

@testable import FoundationModelsAgents

/// A conflict source that holds the build of a reload until a test opens it.
///
/// The build asks the source for the conflict versions of each agent file,
/// thus a source that does not answer holds the build before its swap.
final class ReloadGate: AgentConflictVersionSource {
    /// `true` when the next call of the source holds its caller.
    private let isClosed = Mutex(false)

    /// Releases the held build.
    private let release = DispatchSemaphore(value: 0)

    /// The arrival of a build at the closed gate.
    private let arrival = AsyncStream<Void>.makeStream()

    /// Closes the gate for the next build.
    func close() {
        isClosed.withLock { $0 = true }
    }

    /// Opens the gate, and releases the held build.
    func open() {
        release.signal()
    }

    /// Waits until a build is at the closed gate.
    func waitForArrival() async {
        for await _ in arrival.stream { return }
    }

    /// Holds the first call after ``close()`` until ``open()``.
    ///
    /// - Returns: No version.
    func conflictVersions(of _: URL) -> [AgentConflictVersion] {
        let holds = isClosed.withLock { isClosed in
            defer { isClosed = false }
            return isClosed
        }
        if holds {
            arrival.continuation.yield()
            release.wait()
        }
        return []
    }

    /// Gives no change.
    ///
    /// - Returns: A stream that ended.
    func changes(under _: [URL]) -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

/// An embedder that holds each batch with a text until a gate opens.
struct GatedEmbedder: PooledEmbedding {
    /// The text of the batches to hold.
    let heldText: String

    /// The gate.
    let gate: ScriptedGate

    /// Holds the batch when one of its texts has ``heldText``.
    ///
    /// - Parameter texts: The texts to embed.
    /// - Returns: One vector for each text.
    /// - Throws: `CancellationError` when the task is cancelled at the gate.
    func embed(texts: [String]) async throws -> [[Float]] {
        if texts.contains(where: { $0.contains(heldText) }) {
            try await gate.wait()
        }
        return try await ScriptedEmbeddingContainer().embed(texts: texts)
    }
}
