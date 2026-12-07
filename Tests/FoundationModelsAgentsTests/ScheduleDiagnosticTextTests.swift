import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins the text of the diagnostics of a schedule that does not load: a
/// skipped schedule must not vanish, thus its diagnostic names the file, the
/// key and the bad value, and tells how to correct the value.
@Suite("Schedule diagnostic text")
struct ScheduleDiagnosticTextTests {
    /// One schedule file that does not load, and the texts that the message
    /// of its skip must hold: the key and the bad value.
    struct MessageRow: Sendable, CustomTestStringConvertible {
        /// The code of the skip.
        let code: ScheduleDiagnostic.Code

        /// The lines of the frontmatter.
        let lines: [String]

        /// The body of the file.
        var body = ScheduleFixture.prompt

        /// The texts that the message holds.
        let mentions: [String]

        /// The name of the row in the test report.
        var testDescription: String {
            "\(code.rawValue): \(lines.joined(separator: "; "))"
        }
    }

    /// One row for each skip code of a bad key or of the body.
    private static let messageRows: [MessageRow] = [
        MessageRow(code: .wrongType, lines: ["schedule: [a, b]"], mentions: ["'schedule'", "[a, b]"]),
        MessageRow(code: .wrongType, lines: [ScheduleFixture.scheduleLine, "count: three"], mentions: ["'count'", "three"]),
        MessageRow(code: .wrongType, lines: [ScheduleFixture.scheduleLine, "tags: {a: b}"], mentions: ["'tags'", "{a: b}"]),
        MessageRow(code: .missingSchedule, lines: ["title: x"], mentions: ["'schedule'"]),
        MessageRow(
            code: .invalidSchedule, lines: ["schedule: every weekday at nine"],
            mentions: ["'schedule'", "every weekday at nine"]),
        MessageRow(
            code: .invalidValue, lines: [ScheduleFixture.scheduleLine, "timeZone: Mars/Olympus"],
            mentions: ["'timeZone'", "Mars/Olympus"]),
        MessageRow(
            code: .invalidValue, lines: [ScheduleFixture.scheduleLine, "until: next friday"],
            mentions: ["'until'", "next friday"]),
        MessageRow(code: .invalidValue, lines: [ScheduleFixture.scheduleLine, "count: 0"], mentions: ["'count'", "0"]),
        MessageRow(
            code: .invalidValue, lines: [ScheduleFixture.scheduleLine, "agent: Bad_Agent"],
            mentions: ["'agent'", "Bad_Agent"]),
        MessageRow(
            code: .invalidValue, lines: [ScheduleFixture.scheduleLine, "folder: reports/daily"],
            mentions: ["'folder'", "reports/daily"]),
        MessageRow(
            code: .invalidValue, lines: [ScheduleFixture.scheduleLine, "notify: not-a-session"],
            mentions: ["'notify'", "not-a-session"]),
        MessageRow(code: .missingPrompt, lines: [ScheduleFixture.scheduleLine], body: "\n", mentions: ["body"])
    ]

    /// A date with no time, as a person often writes an end.
    private static let dateOnly = "2027-01-01"

    /// The full date and time of the same day that the message gives.
    private static let sameDayExample = "2027-01-01T00:00:00Z"

    @Test("an until with a date and no time gives a full date and time of the same day that loads")
    func dateOnlyUntilGivesAnExampleThatLoads() throws {
        let refused = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "until: \"\(Self.dateOnly)\""]))
        let corrected = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "until: \"\(Self.sameDayExample)\""]))

        #expect(refused.diagnostics.first?.message.contains("'\(Self.sameDayExample)'") == true)
        #expect(corrected.definitions.map(\.id) == [ScheduleFixture.id])
    }

    @Test("the skip of a bad key names the file, the key and the bad value", arguments: messageRows)
    func skipNamesTheFileTheKeyAndTheValue(row: MessageRow) throws {
        let catalog = try ScheduleFixture.catalog(holding: ScheduleFixture.text(row.lines, body: row.body))
        let skip = try #require(catalog.diagnostics.first { $0.severity == .skip })

        #expect(skip.code == row.code)
        #expect(skip.provenance.url.path.hasSuffix(ScheduleFixture.documentPath()))
        #expect(row.mentions.allSatisfy(skip.message.contains))
    }

    @Test("the skip of a file with no frontmatter, a placeholder, or a bad folder name names the file")
    func fileSkipsNameTheFile() throws {
        let placeholderPath = "schedules/\(ScheduleFixture.id)/.SCHEDULE.md.icloud"
        let badID = "Bad_ID"
        let catalog = try ScheduleFixture.catalog(of: [
            ScheduleFixture.documentPath(of: "plain"): ScheduleFixture.prompt,
            placeholderPath: "",
            ScheduleFixture.documentPath(of: badID): ScheduleFixture.text()
        ])
        let paths = catalog.diagnostics.map { diagnostic in (diagnostic.code, diagnostic.provenance.url.lastPathComponent) }

        #expect(paths.map(\.0) == [.invalidID, .notLocal, .noFrontmatter])
        #expect(paths.map(\.1) == ["SCHEDULE.md", ".SCHEDULE.md.icloud", "SCHEDULE.md"])
        #expect(catalog.diagnostics.first?.message.contains("'\(badID)'") == true)
    }
}
