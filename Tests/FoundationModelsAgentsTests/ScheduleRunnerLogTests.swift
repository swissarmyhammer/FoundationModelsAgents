import Foundation
@testable import FoundationModelsAgents
import Logging
import TelemetryTestSupport
import Testing

/// Pins the log records of `ScheduleRunner`: one record for each start, each
/// failed start, each skip, each miss and each end of a schedule, with the
/// schedule id, the firing number and the reason. No record holds the
/// prompt or the result of a run.
///
/// Each test makes its scheduler in a `TelemetryCapture`, and the capture
/// fails the test when a record holds the prompt or the result.
@Suite("Schedule runner log")
struct ScheduleRunnerLogTests {
    /// The texts that no record may hold: the prompt of the schedule and the
    /// result of its run.
    static let forbidden = [
        ScheduleFixture.prompt.trimmingCharacters(in: .whitespacesAndNewlines), ScheduleRunnerTests.result
    ]

    /// Runs `body` with a started scheduler in a capture, and gives the
    /// records of the capture.
    ///
    /// - Parameters:
    ///   - lines: The lines of the frontmatter of the one schedule.
    ///   - records: The records of the last process.
    ///   - starter: The seam of the firings.
    ///   - body: The steps of the test, after the start.
    /// - Returns: The log records.
    /// - Throws: The error of the file system or the store.
    static func records(
        _ lines: [String] = ScheduleRunnerTests.minutely, records: [ScheduleRecord] = [],
        starter: RecordingFiringStarter = RecordingFiringStarter(),
        _ body: (ScheduleRunnerTests.Setup) async throws -> Void = { _ in }
    ) async throws -> [TelemetryCapture.LogRecord] {
        try await TelemetryCapture.run(forbidding: forbidden) { context in
            let setup = try await ScheduleRunnerTests.makeSetup(lines, records: records, starter: starter)
            try await setup.runner.start()
            try await body(setup)
            await setup.tearDown()
            return context.logRecords
        }
    }

    /// Moves the clock one minute, and fires each schedule that is due.
    ///
    /// - Parameter setup: The setup.
    static func nextMinute(_ setup: ScheduleRunnerTests.Setup) async {
        setup.clock.advance(by: ScheduleRunnerTests.minute)
        await setup.runner.tick()
    }

    /// Gives the one record with `message`.
    ///
    /// - Parameters:
    ///   - message: The message.
    ///   - records: The records.
    /// - Returns: The record.
    /// - Throws: When the records hold no record or more than one with the
    ///   message.
    static func record(
        _ message: String, in records: [TelemetryCapture.LogRecord]
    ) throws -> TelemetryCapture.LogRecord {
        let matching = records.filter { "\($0.message)" == message }
        try #require(matching.count == 1)
        return try #require(matching.first)
    }

    /// Gives the schedule id, the firing number and the reason of a record,
    /// as text.
    ///
    /// - Parameters:
    ///   - record: The record.
    ///   - reasonKey: The key of the reason.
    /// - Returns: The three values, `nil` for an absent key.
    static func fields(
        of record: TelemetryCapture.LogRecord, reasonKey: String = AgentsTelemetry.LogMetadataKey.scheduleReason
    ) -> [String?] {
        [AgentsTelemetry.LogMetadataKey.scheduleID, AgentsTelemetry.LogMetadataKey.scheduleFiring, reasonKey]
            .map { key in record.metadata[key].map { "\($0)" } }
    }

    @Test("a start writes one record with the schedule id, the firing number and the run")
    func startIsLogged() async throws {
        let records = try await Self.records { setup in await Self.nextMinute(setup) }

        let record = try Self.record(AgentsTelemetry.LogMessage.scheduleFired, in: records)
        #expect(Self.fields(of: record).prefix(2) == [ScheduleFixture.id, "1"])
    }

    @Test("a failed start writes one record with the reason of the host")
    func failedStartIsLogged() async throws {
        let reason = "No agent has the name reporter."

        let records = try await Self.records(starter: RecordingFiringStarter(failure: reason)) { setup in
            await Self.nextMinute(setup)
        }

        let record = try Self.record(AgentsTelemetry.LogMessage.scheduleStartFailed, in: records)
        #expect(
            Self.fields(of: record, reasonKey: AgentsTelemetry.LogMetadataKey.scheduleFailure)
                == [ScheduleFixture.id, "1", reason])
    }

    @Test("a skip writes one record that names the firing whose run still works")
    func skipIsLogged() async throws {
        let records = try await Self.records { setup in
            await Self.nextMinute(setup)
            await Self.nextMinute(setup)
        }

        let record = try Self.record(AgentsTelemetry.LogMessage.scheduleSkipped, in: records)
        #expect(Self.fields(of: record) == [ScheduleFixture.id, "1", "the run of firing 1 still works"])
    }

    @Test("a miss writes one record with the count of the missed firings")
    func missIsLogged() async throws {
        let records = try await Self.records(
            records: [ScheduleRunnerTests.savedRecord(created: -10, lastFiring: -5)])

        let record = try Self.record(AgentsTelemetry.LogMessage.scheduleMissed, in: records)
        #expect(
            Self.fields(of: record)
                == [ScheduleFixture.id, "2", "4 firings were missed while the process was down or the computer slept"])
    }

    @Test("an end writes one record with the end reason")
    func endIsLogged() async throws {
        let records = try await Self.records(ScheduleRunnerTests.minutely + ["count: 1"]) { setup in
            await Self.nextMinute(setup)
        }

        let record = try Self.record(AgentsTelemetry.LogMessage.scheduleEnded, in: records)
        #expect(Self.fields(of: record) == [ScheduleFixture.id, "1", "it ran its 'count' of 1 firing"])
    }

    @Test("no record holds the prompt or the result, through a start, a skip, a result and an end")
    func noRecordHoldsContent() async throws {
        let records = try await Self.records(ScheduleRunnerTests.minutely + ["count: 2"]) { setup in
            await Self.nextMinute(setup)
            await Self.nextMinute(setup)
            try await ScheduleRunnerTests.endFirstRun(of: setup)
            await Self.nextMinute(setup)
        }

        #expect(!records.isEmpty)
    }
}
