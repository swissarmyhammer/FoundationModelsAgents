import Foundation
import FoundationModelsRouter
import Synchronization
import ULID

/// A transcript recorder that holds the pump of one session between the
/// record of a response and the end of its answer, until a test opens the
/// gate.
///
/// At the end of a submission, the Router records the `.response` entry and
/// sends `SessionEvent.entryRecorded(id:kind:)` for it. Then it records the
/// generation call of the pass, and then it sends `answered`. The recorder
/// holds the record of that generation call. Thus the follower of a run can
/// use the `entryRecorded` event, and a stop signal of the follower can run,
/// before the answer ends. The order is fixed, and it does not come from the
/// timing of the test.
///
/// The recorder holds one record only: the first generation-call record that
/// comes after the response record number ``responseNumber`` of a session.
/// The recorder keeps no events, thus the sessions record nothing to disk.
///
/// A class, because the Router and the test share one recorder. A `Mutex`
/// guards the state, thus the `Sendable` conformance is compiler-checked.
final class AnswerEndHoldingRecorder: TranscriptRecorder {
    /// The state that the lock guards.
    private struct State {
        /// The count of response records of each session, by session id.
        var responses: [ULID: Int] = [:]

        /// The session whose next generation-call record the recorder holds,
        /// or `nil` before the response record that arms the hold, and after
        /// the hold.
        var armedSession: ULID?

        /// `true` after the response record that armed the hold.
        var isArmed = false

        /// The count of `entryRecorded` events of responses that the run of
        /// the held session used (``AnswerEndHoldingRecorder/isHeldResponse(_:)``).
        var usedResponses = 0
    }

    /// The number of the response record of a session that arms the hold:
    /// `1` for the first response of the session.
    let responseNumber: Int

    /// The gate that releases the held record.
    let gate = ScriptedGate()

    /// The state of the recorder.
    private let state = Mutex(State())

    /// Makes a recorder that holds the session after its response record
    /// number `responseNumber`.
    ///
    /// - Parameter responseNumber: The number of the response record that
    ///   arms the hold: `1` for the first response of a session.
    init(holdingAfterResponse responseNumber: Int) {
        self.responseNumber = responseNumber
    }

    /// Counts one event that the run of the held session used, and tells
    /// if it is the `entryRecorded` event of the response that arms the
    /// hold.
    ///
    /// The record does not give the entry id to a recorder, thus the
    /// recorder finds the event by its number: the event of the response
    /// number ``responseNumber`` of the session.
    ///
    /// - Parameter event: An event that the run used.
    /// - Returns: `true` for the event of the response that arms the hold.
    func isHeldResponse(_ event: SessionEvent) -> Bool {
        guard case .entryRecorded(_, .response) = event else {
            return false
        }
        return state.withLock { state in
            state.usedResponses += 1
            return state.usedResponses == responseNumber
        }
    }

    /// Holds the generation-call record after the armed response until the
    /// gate opens, and drops each record.
    ///
    /// - Parameters:
    ///   - partial: The record.
    ///   - directory: The folder of the session. The recorder does not use
    ///     it.
    func append(_ partial: TranscriptEvent.Partial, to directory: URL?) async {
        if takesHold(of: partial) {
            try? await gate.wait()
        }
    }

    /// Counts a response record, arms the hold at the response record
    /// number ``responseNumber``, and tells if `partial` is the record to
    /// hold.
    ///
    /// - Parameter partial: The record.
    /// - Returns: `true` for the first generation-call record of the armed
    ///   session after the armed response.
    private func takesHold(of partial: TranscriptEvent.Partial) -> Bool {
        state.withLock { state in
            if partial.kind == .response {
                let count = state.responses[partial.sessionId, default: 0] + 1
                state.responses[partial.sessionId] = count
                if count == responseNumber, !state.isArmed {
                    state.armedSession = partial.sessionId
                    state.isArmed = true
                }
                return false
            }
            guard partial.kind == .generationCall, state.armedSession == partial.sessionId else {
                return false
            }
            state.armedSession = nil
            return true
        }
    }
}
