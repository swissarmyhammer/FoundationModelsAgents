import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing
import ULID

/// Pins the read of `schedules/<id>/SCHEDULE.md`: the keys of the
/// frontmatter, the rules and their diagnostics, the layers, and the catalog
/// of the schedules.
///
/// Each row writes its files in a `TemporaryLayer`, and builds the catalog
/// with `ScheduleCatalogBuilder`.
@Suite("Schedule catalog")
struct ScheduleCatalogTests {
    /// One schedule file that does not load, and the one skip that it gives.
    struct SkipRow: Sendable, CustomTestStringConvertible {
        /// What the row is about.
        let name: String

        /// The full text of the schedule file.
        let text: String

        /// The code of the one skip.
        let code: ScheduleDiagnostic.Code

        /// The name of the row in the test report.
        var testDescription: String {
            name
        }
    }

    /// The IANA name of the time zone of the full row.
    private static let timeZoneName = "Europe/Paris"

    /// The end of the full row, as the file writes it.
    private static let until = "2027-06-30T18:00:00Z"

    /// The most firings of the full row.
    private static let count = 20

    /// The session that the full row notifies.
    private static let notify = "01JD0000000000000000000000"

    /// The folder of the full row.
    private static let folder = "/tmp/reports"

    /// The text of a schedule file that writes each key.
    private static let fullText = ScheduleFixture.text([
        "title: Daily report",
        ScheduleFixture.scheduleLine,
        "scheduleText: every weekday at 9",
        "timeZone: \(timeZoneName)",
        "agent: reporter",
        "until: \"\(until)\"",
        "count: \(count)",
        "enabled: true",
        "tags: [report, daily]",
        "folder: \(folder)",
        "machine: studio-mac",
        "notify: \(notify)"
    ])

    /// The rows of a schedule file that does not load.
    private static let skipRows: [SkipRow] = [
        SkipRow(name: "no schedule key", text: ScheduleFixture.text(["title: x"]), code: .missingSchedule),
        SkipRow(
            name: "a schedule in English", text: ScheduleFixture.text(["schedule: every weekday at nine"]),
            code: .invalidSchedule),
        SkipRow(
            name: "a schedule below one minute", text: ScheduleFixture.text(["schedule: every 30 seconds"]),
            code: .invalidSchedule),
        SkipRow(name: "a schedule that is a list", text: ScheduleFixture.text(["schedule: [a, b]"]), code: .wrongType),
        SkipRow(
            name: "an unknown time zone",
            text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "timeZone: Mars/Olympus"]), code: .invalidValue),
        SkipRow(
            name: "an until that is not a date",
            text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "until: next friday"]), code: .invalidValue),
        SkipRow(
            name: "a count below one", text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "count: 0"]),
            code: .invalidValue),
        SkipRow(
            name: "a count that is text", text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "count: three"]),
            code: .wrongType),
        SkipRow(
            name: "an agent that is not an agent id",
            text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "agent: Bad_Agent"]), code: .invalidValue),
        SkipRow(
            name: "a relative folder",
            text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "folder: reports/daily"]), code: .invalidValue),
        SkipRow(
            name: "a notify that is not a session id",
            text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "notify: not-a-session"]), code: .invalidValue),
        SkipRow(
            name: "a machine that is the word this of the tool",
            text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "machine: this"]), code: .invalidValue),
        SkipRow(
            name: "tags that are a mapping", text: ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: {a: b}"]),
            code: .wrongType),
        SkipRow(name: "an empty body", text: ScheduleFixture.text(body: "\n  \n"), code: .missingPrompt),
        SkipRow(name: "a frontmatter that is a list", text: ScheduleFixture.text(["- one"]), code: .noFrontmatter),
        SkipRow(name: "no frontmatter block", text: ScheduleFixture.prompt, code: .noFrontmatter)
    ]

    // MARK: - The read

    @Test("schedules/<id>/SCHEDULE.md gives one schedule, and its id is the folder name")
    func folderNameIsTheID() throws {
        let catalog = try ScheduleFixture.catalog(holding: ScheduleFixture.text())

        #expect(catalog.definitions.map(\.id) == [ScheduleFixture.id])
    }

    @Test("each key of the frontmatter is read")
    func eachKeyIsRead() throws {
        let catalog = try ScheduleFixture.catalog(holding: Self.fullText)
        let schedule = try #require(catalog.definition(named: ScheduleFixture.id))

        #expect(schedule.title == "Daily report")
        #expect(schedule.schedule == .cron(try CronExpression(parsing: ScheduleFixture.cron)))
        #expect(schedule.scheduleText == "every weekday at 9")
        #expect(schedule.timeZone.identifier == Self.timeZoneName)
        #expect(schedule.agent == "reporter")
        #expect(schedule.until == ISO8601DateFormatter().date(from: Self.until))
        #expect(schedule.count == Self.count)
        #expect(schedule.isEnabled)
        #expect(schedule.tags == ["report", "daily"])
        #expect(schedule.folder == URL(filePath: Self.folder, directoryHint: .isDirectory))
        #expect(schedule.machine == "studio-mac")
        #expect(schedule.notify == ULID(ulidString: Self.notify))
        #expect(schedule.layer == .user)
    }

    @Test("the body is the prompt")
    func bodyIsThePrompt() throws {
        let catalog = try ScheduleFixture.catalog(holding: ScheduleFixture.text())

        #expect(catalog.definition(named: ScheduleFixture.id)?.prompt == ScheduleFixture.prompt)
    }

    @Test("a schedule with only schedule and a prompt gets the defaults")
    func absentKeysGiveTheDefaults() throws {
        let catalog = try ScheduleFixture.catalog(holding: ScheduleFixture.text())
        let schedule = try #require(catalog.definition(named: ScheduleFixture.id))

        #expect(schedule.agent == AgentCatalog.defaultAgentID)
        #expect(schedule.timeZone == .current)
        #expect(schedule.isEnabled)
        #expect(schedule.tags.isEmpty)
        #expect(schedule.title == nil)
        #expect(schedule.scheduleText == nil)
        #expect(schedule.until == nil)
        #expect(schedule.count == nil)
        #expect(schedule.folder == nil)
        #expect(schedule.machine == nil)
        #expect(schedule.notify == nil)
    }

    @Test("a valid schedule loads with no diagnostic")
    func validScheduleGivesNoDiagnostic() throws {
        let catalog = try ScheduleFixture.catalog(holding: Self.fullText)

        #expect(catalog.definitions.map(\.id) == [ScheduleFixture.id])
        #expect(catalog.diagnostics.isEmpty)
    }

    @Test("a one-time schedule in the past loads, because the file has no clock")
    func pastOneTimeScheduleLoads() throws {
        let time = "2020-01-01T09:00:00Z"
        let catalog = try ScheduleFixture.catalog(holding: ScheduleFixture.text(["schedule: \"\(time)\""]))
        let date = try #require(ISO8601DateFormatter().date(from: time))

        #expect(catalog.definition(named: ScheduleFixture.id)?.schedule == .once(date))
    }

    // MARK: - The rules

    @Test("a bad field gives one skip, and the schedule does not load", arguments: skipRows)
    func badFieldGivesOneSkip(row: SkipRow) throws {
        let catalog = try ScheduleFixture.catalog(holding: row.text)

        #expect(catalog.definitions.isEmpty)
        #expect(catalog.diagnostics.filter { $0.severity == .skip }.map(\.code) == [row.code])
    }

    @Test("a hand-written machine: this tells to use edit schedule, which writes the id of this Mac")
    func machineWordTellsToUseTheEdit() throws {
        let catalog = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "machine: this"]))

        #expect(
            catalog.diagnostics.first?.message.contains(
                "use update with this id and machine: \"this\" in the group `schedules`") == true)
    }

    @Test("a folder name that is not an id gives the invalid-id skip with no schedule id")
    func invalidFolderNameIsSkipped() throws {
        let catalog = try ScheduleFixture.catalog(of: [ScheduleFixture.documentPath(of: "Bad_ID"): ScheduleFixture.text()])

        #expect(catalog.definitions.isEmpty)
        #expect(catalog.diagnostics.map(\.code) == [.invalidID])
        #expect(catalog.diagnostics.first?.schedule == nil)
    }

    @Test("an unknown key gives one advisory, and the schedule loads")
    func unknownKeyGivesAnAdvisory() throws {
        let catalog = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "color: blue"]))

        #expect(catalog.definitions.map(\.id) == [ScheduleFixture.id])
        #expect(catalog.diagnostics.map(\.code) == [.unknownKey])
        #expect(catalog.diagnostics.first?.severity == .advisory)
    }

    @Test("enabled: false loads the schedule off, with one advisory")
    func disabledScheduleLoadsOff() throws {
        let catalog = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "enabled: false"]))

        #expect(catalog.definition(named: ScheduleFixture.id)?.isEnabled == false)
        #expect(catalog.diagnostics.map(\.code) == [.disabledSchedule])
        #expect(catalog.diagnostics.first?.severity == .advisory)
    }

    @Test("an enabled value that is not true or false loads the schedule off, with one warning")
    func invalidEnabledLoadsOff() throws {
        let catalog = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "enabled: \"no\""]))

        #expect(catalog.definition(named: ScheduleFixture.id)?.isEnabled == false)
        #expect(catalog.diagnostics.map(\.code) == [.invalidEnabled])
        #expect(catalog.diagnostics.first?.severity == .warning)
    }

    @Test("a folder of a project schedule is ignored with one advisory: it starts in its project folder")
    func projectFolderIsIgnored() throws {
        let catalog = try ScheduleFixture.catalog(
            holding: ScheduleFixture.text([ScheduleFixture.scheduleLine, "folder: \(Self.folder)"]), source: .project)
        let schedule = try #require(catalog.definition(named: ScheduleFixture.id))

        #expect(schedule.layer == .project)
        #expect(schedule.folder == nil)
        #expect(catalog.diagnostics.map(\.code) == [.ignoredFolder])
    }

    @Test("a placeholder schedules/<id>/.SCHEDULE.md.<suffix> gives the not-local skip")
    func placeholderGivesTheNotLocalSkip() throws {
        let catalog = try ScheduleFixture.catalog(of: ["schedules/\(ScheduleFixture.id)/.SCHEDULE.md.icloud": ""])

        #expect(catalog.definitions.isEmpty)
        #expect(catalog.diagnostics.map(\.code) == [.notLocal])
    }

    // MARK: - The layers and the catalog

    @Test("the project copy of a schedule wins over the user copy, with one hidden-copy advisory")
    func projectCopyWins() throws {
        let user = try TemporaryLayer.make(holding: [ScheduleFixture.documentPath(): ScheduleFixture.text()])
        let project = try TemporaryLayer.make(holding: [ScheduleFixture.documentPath(): ScheduleFixture.text()])
        defer {
            try? user.delete()
            try? project.delete()
        }

        let catalog = ScheduleCatalogBuilder.build(localLayers: [user.userLayer, project.layer])

        #expect(catalog.definition(named: ScheduleFixture.id)?.layer == .project)
        #expect(catalog.diagnostics.map(\.code) == [.hiddenCopy])
    }

    @Test("a defaults layer gives no schedule, and the user layer above it gives its schedule")
    func defaultsLayerGivesNoSchedule() throws {
        let defaults = try TemporaryLayer.make(holding: [ScheduleFixture.documentPath(of: "alpha"): ScheduleFixture.text()])
        let user = try TemporaryLayer.make(holding: [ScheduleFixture.documentPath(of: "zeta"): ScheduleFixture.text()])
        defer {
            try? defaults.delete()
            try? user.delete()
        }

        let catalog = ScheduleCatalogBuilder.build(localLayers: [defaults.layer(source: .defaults), user.userLayer])

        #expect(catalog.definitions.map(\.id) == ["zeta"])
    }

    @Test("the definitions are sorted by id, and a bad schedule does not stop a good one")
    func definitionsAreSortedByID() throws {
        let catalog = try ScheduleFixture.catalog(of: [
            ScheduleFixture.documentPath(of: "zeta"): ScheduleFixture.text(),
            ScheduleFixture.documentPath(of: "broken"): ScheduleFixture.text(["title: x"]),
            ScheduleFixture.documentPath(of: "alpha"): ScheduleFixture.text()
        ])

        #expect(catalog.definitions.map(\.id) == ["alpha", "zeta"])
    }

    @Test("a lookup by id gives the schedule, and nil for an id that no schedule has")
    func lookupByID() throws {
        let catalog = try ScheduleFixture.catalog(holding: ScheduleFixture.text())

        #expect(catalog.definition(named: ScheduleFixture.id)?.id == ScheduleFixture.id)
        #expect(catalog.definition(named: "no-such-schedule") == nil)
    }

    // MARK: - The registry

    @Test("the registry gives no schedule before its first load, and the schedules of its layers after it")
    func registryGivesTheSchedulesAfterLoad() async throws {
        let layer = try TemporaryLayer.make(holding: [ScheduleFixture.documentPath(): ScheduleFixture.text()])
        defer { try? layer.delete() }
        let registry = AgentRegistry(layers: [layer.userLayer], watchService: nil)
        let before = registry.scheduleCatalog()

        try await registry.load()

        #expect(before.definitions.isEmpty)
        #expect(registry.scheduleCatalog().definitions.map(\.id) == [ScheduleFixture.id])
    }
}
