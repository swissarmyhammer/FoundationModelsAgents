import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins the decode of a schedule frontmatter: the same colon retry and the
/// same decode-failure advisory as an agent file.
@Suite("Schedule decode")
struct ScheduleDecodeTests {
    /// A title with an unquoted `: `, which strict YAML reads as a nested
    /// mapping.
    private static let colonTitle = "Report: daily"

    @Test("a title with an unquoted ': ' loads after the colon retry, with one decode-note advisory")
    func colonTitleLoadsAfterTheRetry() throws {
        let catalog = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "title: \(Self.colonTitle)"]))

        #expect(catalog.definition(named: ScheduleFixture.id)?.title == Self.colonTitle)
        #expect(catalog.diagnostics.map(\.code) == [.decodeNote])
        #expect(catalog.diagnostics.first?.severity == .advisory)
    }

    @Test("a frontmatter that does not decode gives the decode-failure advisory, then the no-frontmatter skip")
    func undecodableFrontmatterGivesTheDecodeFailure() throws {
        let catalog = try ScheduleFixture.catalog(holding: ScheduleFixture.text(["schedule: [unclosed"]))

        #expect(catalog.diagnostics.map(\.code) == [.decodeFailure, .noFrontmatter])
        #expect(catalog.diagnostics.first?.severity == .advisory)
    }
}
