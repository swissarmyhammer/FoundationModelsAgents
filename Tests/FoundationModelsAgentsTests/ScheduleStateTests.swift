import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins `ScheduleState` and `ScheduleEnd.of(_:record:)`: the state, the end
/// and the next firing of a schedule, from its file and the record of this
/// machine, with no clock.
@Suite("Schedule state")
struct ScheduleStateTests {
    /// The time that the record of each row was made: 2027-01-15T08:00:00Z.
    static let created = Date(timeIntervalSince1970: 1_800_000_000)

    /// One hour, in seconds.
    static let hour: TimeInterval = 3600

    /// A recurring schedule: each hour from ``created``.
    static let hourly = "schedule: every 1 hour"

    /// The count of firings of the count rows.
    static let count = 2

    /// The `count` line of the count rows.
    static let countLine = "count: \(count)"

    /// One schedule file and its record, and the end that the check must
    /// give.
    struct EndRow: Sendable, CustomTestStringConvertible {
        /// What the row is about.
        let name: String

        /// The lines of the frontmatter.
        let lines: [String]

        /// The run count of the record.
        var runCount = 0

        /// The last firing of the record, in hours after ``created``, or
        /// `nil` for none.
        var lastFiring: TimeInterval?

        /// The end that the check must give, or `nil` for no end.
        let end: ScheduleEnd?

        /// The name of the row in the test report.
        var testDescription: String {
            name
        }
    }

    /// Gives the time `hours` after ``created``.
    ///
    /// - Parameter hours: The hours. A negative value is earlier.
    /// - Returns: The time.
    static func time(_ hours: TimeInterval) -> Date {
        created.addingTimeInterval(hours * hour)
    }

    /// Gives the ISO 8601 text of the time `hours` after ``created``.
    ///
    /// - Parameter hours: The hours.
    /// - Returns: The text, in UTC.
    static func text(_ hours: TimeInterval) -> String {
        ISO8601DateFormatter().string(from: time(hours))
    }

    /// The rows of the end.
    static let endRows: [EndRow] = [
        EndRow(name: "a count that the run count reached ends the schedule", lines: [hourly, countLine],
            runCount: count, end: .countReached(count)),
        EndRow(name: "a count above the run count does not end the schedule", lines: [hourly, countLine],
            runCount: count - 1, end: nil),
        EndRow(name: "a one-time schedule that has not fired has not ended", lines: ["schedule: \(text(1))"],
            end: nil),
        EndRow(name: "a one-time schedule that fired has ended", lines: ["schedule: \(text(1))"], lastFiring: 1,
            end: .oneTimePassed(time(1))),
        EndRow(name: "a one-time schedule that this machine first saw after its time has ended",
            lines: ["schedule: \(text(-1))"], end: .oneTimePassed(time(-1))),
        EndRow(name: "an until before the next firing ends the schedule", lines: [hourly, "until: \(text(0.5))"],
            end: .untilReached(time(0.5))),
        EndRow(name: "an until at the next firing does not end the schedule", lines: [hourly, "until: \(text(1))"],
            end: nil)
    ]

    /// Reads the one schedule of a file with the frontmatter `lines`.
    ///
    /// - Parameter lines: The lines of the frontmatter.
    /// - Returns: The schedule.
    /// - Throws: When the file does not load.
    static func definition(_ lines: [String]) throws -> ScheduleDefinition {
        try #require(try ScheduleFixture.definition(lines))
    }

    /// Makes the record of the schedule, made at ``created``.
    ///
    /// - Parameters:
    ///   - runCount: The run count.
    ///   - lastFiring: The last firing, in hours after ``created``, or `nil`.
    ///   - resumedAt: The time that the schedule fired here again, in hours
    ///     after ``created``, or `nil`.
    /// - Returns: The record.
    static func record(runCount: Int = 0, lastFiring: TimeInterval? = nil, resumedAt: TimeInterval? = nil)
        -> ScheduleRecord
    {
        var record = ScheduleRecord(id: ScheduleFixture.id, created: created)
        record.runCount = runCount
        record.lastFiring = lastFiring.map(time)
        record.resumedAt = resumedAt.map(time)
        return record
    }

    // MARK: - End

    @Test("the end of a schedule from its file and its record", arguments: endRows)
    func endOfSchedule(row: EndRow) throws {
        let definition = try Self.definition(row.lines)

        let end = ScheduleEnd.of(definition, record: Self.record(runCount: row.runCount, lastFiring: row.lastFiring))

        #expect(end == row.end)
    }

    // MARK: - State

    @Test("the next firing is the first firing after the last firing")
    func nextFiringFollowsTheLastFiring() throws {
        let state = ScheduleState(definition: try Self.definition([Self.hourly]), record: Self.record(lastFiring: 1))

        #expect(state.nextFiring == Self.time(2))
    }

    @Test("the next firing of a schedule that fires here again is the first firing after that time")
    func nextFiringFollowsTheResume() throws {
        let record = Self.record(lastFiring: 1, resumedAt: 3.5)

        let state = ScheduleState(definition: try Self.definition([Self.hourly]), record: record)

        #expect(state.nextFiring == Self.time(4))
    }

    @Test("a schedule that its file turns off is paused")
    func offIsPaused() throws {
        let state = ScheduleState(
            definition: try Self.definition([Self.hourly, "enabled: false"]), record: Self.record())

        #expect(state.state == .paused)
    }

    @Test("a paused schedule has no next firing")
    func pausedHasNoNextFiring() throws {
        let state = ScheduleState(
            definition: try Self.definition([Self.hourly, "enabled: false"]), record: Self.record())

        #expect(state.nextFiring == nil)
    }

    @Test("an ended schedule that its file turns off is ended, not paused")
    func endedWinsOverOff() throws {
        let definition = try Self.definition([Self.hourly, Self.countLine, "enabled: false"])

        let state = ScheduleState(definition: definition, record: Self.record(runCount: Self.count))

        #expect(state.state == .ended)
    }

    @Test("an until before the next firing gives why it ended, as the scheduler sees it")
    func untilGivesTheReason() throws {
        let definition = try Self.definition([Self.hourly, "until: \(Self.text(0.5))", "timeZone: UTC"])

        let state = ScheduleState(definition: definition, record: Self.record())

        #expect(state.endReason == "its next firing is later than its 'until' time 2027-01-15T08:30:00Z")
    }

    @Test("an ended schedule gives why it ended")
    func endedGivesTheReason() throws {
        let definition = try Self.definition([Self.hourly, Self.countLine])

        let state = ScheduleState(definition: definition, record: Self.record(runCount: Self.count))

        #expect(state.endReason == "it ran its 'count' of 2 firings")
    }
}
