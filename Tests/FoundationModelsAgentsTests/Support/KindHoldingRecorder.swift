import Foundation
import FoundationModelsRouter
import Synchronization

/// A transcript recorder that holds the first record of one kind until a test opens its gate,
/// and writes each record through a base recorder.
///
/// A restore onto another resident model writes its `modelChanged` record after the Router
/// reserved the id of the session and before the session is live (Router 21a93adc). A test that
/// holds that record holds the restore at that point, with no sleep and no time limit. The base
/// recorder writes each record to disk, also the held record after the gate opens, thus the
/// recording stays whole.
///
/// A class, because the Router and the test share one recorder. A `Mutex` guards the state, thus
/// the `Sendable` conformance is compiler-checked.
final class KindHoldingRecorder: TranscriptRecorder {
    /// The recorder that writes each record.
    private let base: any TranscriptRecorder

    /// The kind of the record that waits at the gate.
    private let heldKind: TranscriptEvent.Kind

    /// `true` after the recorder held its one record.
    private let hasHeld = Mutex(false)

    /// The gate that releases the held record.
    let gate = ScriptedGate()

    /// Makes a recorder that holds the first record of `heldKind`.
    ///
    /// - Parameters:
    ///   - base: The recorder that writes each record, for example the recorder of the router
    ///     that recorded the session.
    ///   - heldKind: The kind of the record that waits at the gate.
    init(base: any TranscriptRecorder, holding heldKind: TranscriptEvent.Kind) {
        self.base = base
        self.heldKind = heldKind
    }

    /// Writes `partial` through the base recorder, after the gate opens when it is the first
    /// record of the held kind.
    ///
    /// - Parameters:
    ///   - partial: The record.
    ///   - directory: The folder of the session.
    func append(_ partial: TranscriptEvent.Partial, to directory: URL?) async {
        if takesHold(of: partial) {
            try? await gate.wait()
        }
        await base.append(partial, to: directory)
    }

    /// Tells if `partial` is the record to hold, and notes the hold.
    ///
    /// - Parameter partial: The record.
    /// - Returns: `true` for the first record of the held kind.
    private func takesHold(of partial: TranscriptEvent.Partial) -> Bool {
        guard partial.kind == heldKind else { return false }
        return hasHeld.withLock { hasHeld in
            defer { hasHeld = true }
            return !hasHeld
        }
    }
}
