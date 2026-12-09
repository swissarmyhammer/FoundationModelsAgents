import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the read side of the tags of the schedules (`docs/SHARED-SURFACES.md`
/// of FoundationModelsExtras, section "Tags"): the effective tags of a
/// schedule are the tags of its `SCHEDULE.md`, then the tags of its entry in
/// `schedules.facts.yaml` of the user layer, and the facts file gives its
/// findings in the diagnostics of the schedule catalog.
@Suite("Schedule tags catalog")
struct ScheduleTagsCatalogTests {
    /// The facts file of the schedules, relative to the user layer root.
    private static let factsPath = "schedules.facts.yaml"

    /// The schedule file with the one file tag `report`.
    private static let taggedText = ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: [report]"])

    /// Builds the schedule catalog of a registry over one user layer.
    ///
    /// - Parameter files: The text of each file, by its path relative to the
    ///   root.
    /// - Returns: The catalog.
    /// - Throws: The error of the file system or of the load.
    private static func catalog(of files: [String: String]) async throws -> ScheduleCatalog {
        let layer = try TemporaryLayer.make(holding: files)
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.userLayer], watchService: nil)
        try await registry.load()
        return registry.scheduleCatalog()
    }

    @Test("the tags of a schedule are the tags of its file, then the tags of its facts entry")
    func effectiveTags() async throws {
        let catalog = try await Self.catalog(of: [
            ScheduleFixture.documentPath(): Self.taggedText,
            Self.factsPath: "\(ScheduleFixture.id):\n  tags: [daily, Report]\n"
        ])

        #expect(catalog.tags(of: ScheduleFixture.id) == ["report", "daily"])
    }

    @Test("a facts entry of an id that is no schedule gives FACTS_ORPHAN")
    func orphanEntry() async throws {
        let catalog = try await Self.catalog(of: [
            ScheduleFixture.documentPath(): Self.taggedText, Self.factsPath: "gone:\n  tags: [old]\n"
        ])

        #expect(catalog.diagnostics.map(\.code) == [.factsOrphan])
    }

    @Test("a facts entry of a schedule that did not load is not an orphan")
    func failedScheduleIsKnown() async throws {
        let catalog = try await Self.catalog(of: [
            ScheduleFixture.documentPath(): ScheduleFixture.text(["title: x"]),
            Self.factsPath: "\(ScheduleFixture.id):\n  tags: [old]\n"
        ])

        #expect(!catalog.diagnostics.map(\.code).contains(.factsOrphan))
    }

    @Test("a facts entry with enabled gives IGNORED_FACTS_ENABLED: the file of a schedule holds enabled")
    func ignoredEnabled() async throws {
        let catalog = try await Self.catalog(of: [
            ScheduleFixture.documentPath(): Self.taggedText, Self.factsPath: "\(ScheduleFixture.id):\n  enabled: false\n"
        ])

        #expect(catalog.diagnostics.map(\.code) == [.ignoredFactsEnabled])
    }

    @Test("a facts file that does not parse gives FACTS_INVALID")
    func invalidFacts() async throws {
        let catalog = try await Self.catalog(of: [
            ScheduleFixture.documentPath(): Self.taggedText, Self.factsPath: "- [unclosed\n"
        ])

        #expect(catalog.diagnostics.map(\.code) == [.factsInvalid])
    }
}
