@testable import FoundationModelsAgents
import Synchronization
import ULID

/// A ``ScheduleSessionHost`` that records each request and each mail.
///
/// Each session that it opens has a run whose result is ready at once, thus
/// a test reads the result with no wait. It refuses each request when the
/// test gives it a refusal. Only the sessions of `openSessions` get mail.
final class RecordingSessionHost: ScheduleSessionHost, Sendable {
    /// One mail that the starter sent.
    struct Mail: Sendable, Equatable {
        /// The text of the mail.
        let text: String

        /// The session that the mail was for.
        let session: ULID

        /// `true` when the session was open and got the mail.
        let isDelivered: Bool
    }

    /// The requests and the mails so far.
    private struct State {
        /// The requests so far, oldest first.
        var requests: [ScheduleSessionRequest] = []

        /// The mails so far, oldest first, also to sessions that are not
        /// open.
        var mails: [Mail] = []
    }

    /// The id of the run of each session that the host opens.
    let runID = ULID()

    /// The result of the run of each session that the host opens.
    let result: String

    /// The reason of each refusal, or `nil` for a host that opens each
    /// session.
    private let refusal: String?

    /// The sessions that are open.
    private let openSessions: Set<ULID>

    /// The state.
    private let state = Mutex(State())

    /// Makes the host.
    ///
    /// - Parameters:
    ///   - result: The result of the run of each session.
    ///   - refusal: The reason of each refusal, or `nil` for a host that
    ///     opens each session. The default is `nil`.
    ///   - openSessions: The sessions that are open. The default is none.
    init(result: String, refusal: String? = nil, openSessions: Set<ULID> = []) {
        self.result = result
        self.refusal = refusal
        self.openSessions = openSessions
    }

    /// The requests so far, oldest first.
    var requests: [ScheduleSessionRequest] {
        state.withLock { $0.requests }
    }

    /// The mails so far, oldest first.
    var mails: [Mail] {
        state.withLock { $0.mails }
    }

    /// Records the request, and opens a session whose run has its result at
    /// once, or refuses.
    ///
    /// - Parameter request: The request of one firing.
    /// - Returns: The run, or the refusal.
    func openRootSession(for request: ScheduleSessionRequest) -> ScheduleFiringStart {
        state.withLock { $0.requests.append(request) }
        if let refusal {
            return .failed(refusal)
        }
        let result = result
        return .started(ScheduleFiringRun(id: runID) { result })
    }

    /// Records the mail, and delivers it when the session is open.
    ///
    /// - Parameters:
    ///   - text: The text of the mail.
    ///   - session: The session.
    /// - Returns: `true` when the session is open.
    func mail(_ text: String, toOpenSession session: ULID) -> Bool {
        let isOpen = openSessions.contains(session)
        state.withLock { $0.mails.append(Mail(text: text, session: session, isDelivered: isOpen)) }
        return isOpen
    }
}
