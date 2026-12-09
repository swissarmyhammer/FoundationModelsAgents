import FoundationModelsRouter
import Logging
import ULID

extension AgentEnvironment {
    /// Marks a session ended with the host closure, and writes the record of a mark that did not
    /// happen. This is the one place that calls ``sessionEnding``, thus the run and the restore
    /// treat each error the same way.
    ///
    /// A mark that the Router refuses for a suspended session is not an error: the host
    /// suspended the session for a shutdown, and the session stays unended on purpose, so the
    /// next process restores it. The call logs it at info level.
    ///
    /// - Parameters:
    ///   - session: The session to mark.
    ///   - reason: Why the session ended.
    ///   - metadata: The metadata of the records, for example the identity of the run.
    /// - Returns: The result of the mark. `.marked` also when the environment has no closure.
    func markSessionEnded(_ session: ULID, reason: SessionEndReason, metadata: Logger.Metadata) async -> SessionEndMark {
        guard let sessionEnding else { return .marked }
        do {
            try await sessionEnding(session, reason)
            return .marked
        } catch SessionEndedMarkerError.sessionSuspended {
            makeRunLogger().info("\(AgentsTelemetry.LogMessage.sessionEndMarkSuspended)", metadata: metadata)
            return .suspended
        } catch {
            var failed = metadata
            failed[AgentsTelemetry.LogMetadataKey.errorType] = .string(String(describing: type(of: error)))
            makeRunLogger().error("\(AgentsTelemetry.LogMessage.sessionEndMarkFailed)", metadata: failed)
            return .failed(reason: String(describing: error))
        }
    }
}

/// The result of the mark of the end of a session.
enum SessionEndMark: Sendable, Equatable {
    /// The session is marked as ended.
    case marked

    /// The Router refused the mark, because the host suspended the session for a shutdown. The
    /// session stays unended on purpose, so the next process restores it.
    case suspended

    /// The mark failed, for example because the disk is full. The error is logged. `reason` is
    /// the description of the error.
    case failed(reason: String)
}
