import Foundation
import ULID

/// What occurred to one schedule on this machine: the stored half of its
/// state.
///
/// A record is not a cache. It holds only the facts that the file of the
/// schedule cannot give: when this machine first saw the schedule, its
/// firings, its runs and its results. The state of the schedule, its end and
/// its next firing are not stored: ``ScheduleState`` computes them from the
/// definition and the record, thus they always agree with the file.
///
/// The host stores one record for each schedule that this machine fires,
/// through a ``ScheduleStateStore``. The record is never in the synced file
/// of the schedule. The key is the id of the schedule: the precedence of the
/// layers gives one schedule for each id.
public struct ScheduleRecord: Sendable, Equatable, Codable {
    /// The id of the schedule: the name of its folder.
    public let id: String

    /// The time that this machine first saw the schedule. An interval counts
    /// from it, and the first firing is the first time after it.
    public let created: Date

    /// The time of the last firing: a firing that started a run, that was
    /// skipped, or that could not start. `nil` before the first firing.
    public internal(set) var lastFiring: Date?

    /// The result of the last run that ended, or why the last firing could
    /// not start a run. `nil` before the first result.
    public internal(set) var lastResult: String?

    /// The run of the firing that works now, or `nil`.
    public internal(set) var liveRunID: ULID?

    /// The count of firings that started a run, or that tried to.
    public internal(set) var runCount = 0

    /// The count of firings that were skipped, because the run of the
    /// previous firing still worked.
    public internal(set) var skippedCount = 0

    /// The count of firings that were missed while the process was down or
    /// the computer slept. The missed firings of one gap run one time.
    public internal(set) var missedCount = 0

    /// The time that this machine saw the schedule stop firing here: it was
    /// turned off, or it moved to another machine. `nil` while it fires
    /// here.
    public internal(set) var pausedAt: Date?

    /// The time that this machine last saw the schedule fire here again
    /// after ``pausedAt``, or `nil`. The firings of the pause do not run: the
    /// next firing is the first one after this time.
    public internal(set) var resumedAt: Date?

    /// Makes the record of a schedule that this machine sees for the first
    /// time.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - created: The current time.
    init(id: String, created: Date) {
        self.id = id
        self.created = created
    }
}
