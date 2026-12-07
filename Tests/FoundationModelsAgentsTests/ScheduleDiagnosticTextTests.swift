import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins the text of the diagnostics of a schedule that does not load: a
/// skipped schedule must not vanish, thus its diagnostic names the file, the
/// key and the bad value, and tells how to correct the value.
@Suite("Schedule diagnostic text")
struct ScheduleDiagnosticTextTests {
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
}
