import FoundationModelsExtras

/// Why `start schedule` of the `schedules` tool, or `startSchedule` of the
/// `schedules` endpoint, started no run. It is one two-part error (Extras
/// `docs/SHARED-SURFACES.md`, "The two-part error") with the code
/// `INVALID_SCHEDULE`: the tool answers its `toolAnswer`, and the endpoint
/// gives the same value as a GraphQL error.
enum ScheduleStartRefusal: CodedError, Equatable {
    /// A run of the schedule works now.
    case running(id: String, runID: String)

    /// The schedule has ended. `reason` tells why, as a clause.
    case ended(id: String, reason: String)

    /// The scheduler of this Mac has not read the schedule yet.
    case notRead(id: String)

    /// This Mac does not fire the schedule. `place` tells which Mac fires
    /// it, and how to move it, for a model.
    case notHere(id: String, place: String)

    /// The code of the refusal: `INVALID_SCHEDULE`.
    var code: String {
        SchedulesAliases.schedule.errorCodes.invalid
    }

    /// The text for a person: what is wrong, in Apple's style.
    var message: String {
        switch self {
        case .running(let id, _): "The schedule “\(id)” is already running, so it wasn’t run again."
        case .ended(let id, _): "The schedule “\(id)” has ended, so it wasn’t run."
        case .notRead(let id): "This Mac hasn’t read the schedule “\(id)” yet. Try again."
        case .notHere(let id, _): "The schedule “\(id)” doesn’t run on this Mac."
        }
    }

    /// The text for a model: what is wrong, and what to do next.
    var correction: String? {
        switch self {
        case .running(let id, let runID):
            "The run `\(runID)` of the schedule `\(id)` works now, thus nothing started. Try again when it ends."
        case .ended(let id, let reason):
            "The schedule `\(id)` has ended, because \(reason), thus nothing started. "
                + ScheduleWriterError.reactivation
        case .notRead(let id):
            "The scheduler of this Mac has not read the schedule `\(id)` yet. Try again."
        case .notHere(let id, let place):
            "The schedule `\(id)` does not start here. \(place)"
        }
    }
}
