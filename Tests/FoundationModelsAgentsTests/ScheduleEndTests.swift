import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins `ScheduleEnd`: the end of a schedule that its file alone shows, at a
/// fixed time.
@Suite("Schedule end")
struct ScheduleEndTests {
    /// One schedule, the current time of the check, and the end that the
    /// check must give.
    struct Row: Sendable, CustomTestStringConvertible {
        /// What the row is about.
        let name: String

        /// When the schedule fires.
        let schedule: AgentScheduleSpec

        /// The `until` time, or `nil`.
        let until: Date?

        /// The end that the check must give, or `nil` for no end.
        let end: ScheduleEnd?

        /// The name of the row in the test report.
        var testDescription: String {
            name
        }
    }

    /// The current time of each row.
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// One hour, in seconds.
    private static let hour: TimeInterval = 3600

    /// A time one hour before `now`.
    private static let earlier = now.addingTimeInterval(-hour)

    /// A time one hour after `now`.
    private static let later = now.addingTimeInterval(hour)

    /// A recurring schedule: each hour.
    private static let hourly = AgentScheduleSpec.interval(seconds: Int(hour))

    /// The rows.
    static let rows: [Row] = [
        Row(name: "a one-time schedule before now has ended", schedule: .once(earlier), until: nil,
            end: .oneTimePassed(earlier)),
        Row(name: "a one-time schedule at now has ended", schedule: .once(now), until: nil, end: .oneTimePassed(now)),
        Row(name: "a one-time schedule after now has not ended", schedule: .once(later), until: nil, end: nil),
        Row(name: "an until before now has ended", schedule: hourly, until: earlier, end: .untilPassed(earlier)),
        Row(name: "an until at now has ended", schedule: hourly, until: now, end: .untilPassed(now)),
        Row(name: "an until after now has not ended", schedule: hourly, until: later, end: nil),
        Row(name: "a recurring schedule with no until has not ended", schedule: hourly, until: nil, end: nil)
    ]

    @Test("the end of a schedule from its file at a fixed time", arguments: rows)
    func endOfSchedule(row: Row) {
        #expect(ScheduleEnd.of(schedule: row.schedule, until: row.until, at: Self.now) == row.end)
    }
}
