@testable import FoundationModelsAgents
import Synchronization
import ULID

/// A ``ScheduleFiringStarter`` that records each firing, and whose runs end
/// only when the test ends them with ``finish(_:with:)``.
final class RecordingFiringStarter: ScheduleFiringStarter, Sendable {
    /// One firing that the scheduler asked for.
    struct Firing: Sendable, Equatable {
        /// The id of the schedule.
        let id: String

        /// The number of the firing.
        let number: Int
    }

    /// The firings so far, and the end of each run that started.
    private struct State {
        /// The firings so far, oldest first.
        var firings: [Firing] = []

        /// The end of the run of each firing that started, by position in
        /// ``firings``.
        var ends: [Int: AsyncStream<String>.Continuation] = [:]
    }

    /// The reason of each failed start, or `nil` for a start that starts a
    /// run.
    private let failure: String?

    /// The state.
    private let state = Mutex(State())

    /// Makes the starter.
    ///
    /// - Parameter failure: The reason of each failed start, or `nil` for a
    ///   starter that starts each run. The default is `nil`.
    init(failure: String? = nil) {
        self.failure = failure
    }

    /// The firings so far, oldest first.
    var firings: [Firing] {
        state.withLock { $0.firings }
    }

    /// Records the firing, and starts a run that ends when the test ends it,
    /// or fails with the reason of the starter.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - number: The number of the firing.
    /// - Returns: The run, or the failure.
    func start(_ definition: ScheduleDefinition, firing number: Int) -> ScheduleFiringStart {
        let (result, end) = AsyncStream<String>.makeStream()
        state.withLock { state in
            if failure == nil {
                state.ends[state.firings.count] = end
            }
            state.firings.append(Firing(id: definition.id, number: number))
        }
        if let failure {
            return .failed(failure)
        }
        return .started(
            ScheduleFiringRun(id: ULID()) {
                for await text in result {
                    return text
                }
                return ""
            })
    }

    /// Ends the run of one firing with a result.
    ///
    /// - Parameters:
    ///   - position: The position of the firing in ``firings``.
    ///   - result: The result of the run.
    func finish(_ position: Int, with result: String) {
        let end = state.withLock { $0.ends.removeValue(forKey: position) }
        end?.yield(result)
        end?.finish()
    }

    /// Ends each run that has not ended, with no result.
    func finishAll() {
        let ends = state.withLock { state in
            defer { state.ends.removeAll() }
            return Array(state.ends.values)
        }
        for end in ends {
            end.finish()
        }
    }
}
