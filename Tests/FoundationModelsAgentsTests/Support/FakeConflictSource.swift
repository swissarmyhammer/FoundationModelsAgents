import Foundation
@testable import FoundationModelsAgents
import Synchronization

/// A conflict version source that a test controls.
///
/// ``set(_:for:)`` changes the versions of the file of one agent, by the
/// name of its folder, and sends a value to each stream of
/// ``changes(under:)``. The termination of a stream gives a value on
/// ``terminations``.
final class FakeConflictSource: AgentConflictVersionSource {
    /// The versions of the file of each agent, by the name of its folder.
    private let versions = Mutex<[String: [AgentConflictVersion]]>([:])

    /// The continuation of each open stream of ``changes(under:)``, by a key
    /// of its own.
    private let followers = Mutex<[UUID: AsyncStream<Void>.Continuation]>([:])

    /// The roots of each call of ``changes(under:)``, in order.
    private let roots = Mutex<[[URL]]>([])

    /// The continuation of ``terminations``.
    private let terminated: AsyncStream<Void>.Continuation

    /// One value for each stream of ``changes(under:)`` that terminated.
    let terminations: AsyncStream<Void>

    /// Makes a source with no version.
    init() {
        (terminations, terminated) = AsyncStream<Void>.makeStream()
    }

    /// The roots of each call of ``changes(under:)``, in order.
    var followedRoots: [[URL]] {
        roots.withLock { $0 }
    }

    /// Sets the versions of the file of one agent, and sends a value to each
    /// open stream.
    ///
    /// - Parameters:
    ///   - list: The versions.
    ///   - id: The name of the folder of the agent.
    func set(_ list: [AgentConflictVersion], for id: String) {
        versions.withLock { $0[id] = list }
        followers.withLock { followers in
            for follower in followers.values {
                follower.yield()
            }
        }
    }

    /// Gives the versions of the file of one agent, by the name of the
    /// folder of the file.
    ///
    /// - Parameter url: The URL of the agent file.
    /// - Returns: The versions.
    func conflictVersions(of url: URL) -> [AgentConflictVersion] {
        let id = url.deletingLastPathComponent().lastPathComponent
        return versions.withLock { $0[id] ?? [] }
    }

    /// Gives a stream that gets a value for each ``set(_:for:)`` call.
    ///
    /// - Parameter roots: The roots to follow.
    /// - Returns: The stream.
    func changes(under roots: [URL]) -> AsyncStream<Void> {
        self.roots.withLock { $0.append(roots) }
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let key = UUID()
        followers.withLock { $0[key] = continuation }
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            _ = followers.withLock { $0.removeValue(forKey: key) }
            terminated.yield()
        }
        return stream
    }
}
