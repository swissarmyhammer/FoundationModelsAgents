import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the read operations of the `schedules` tool: `list schedules`,
/// `show schedule`, `search schedules` and `list diagnostics`. Each item
/// shows the state of the scheduler of this Mac, and the display name of the
/// Mac that fires it, never its id. A schedule file that did not load stays
/// in the list with its reason.
@Suite("Schedules tool reads")
struct SchedulesToolReadTests {
    /// The lines of a schedule of another Mac.
    private static let otherLines = [ScheduleFixture.scheduleLine, "machine: other-mac-hash"]

    /// The lines of a schedule that names no Mac.
    private static let unassignedLines = [ScheduleFixture.scheduleLine]

    /// The one call that moves a schedule to this Mac, as the answer writes
    /// it.
    private static let moveCall = ScheduleState.moveToThisMac(id: ScheduleFixture.id)

    // MARK: - list schedules

    @Test("list schedules with no schedule says that there is none")
    func emptyList() async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = try await harness.perform("list schedules")

        #expect(answer.contains("No schedules"))
        await harness.tearDown()
    }

    @Test("a schedule of this Mac shows its state and the display name of this Mac")
    func ownScheduleShowsTheMac() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("list schedules")

        #expect(answer.contains("- \(ScheduleFixture.id)"), "\(answer)")
        #expect(answer.contains("state: ACTIVE"), "\(answer)")
        #expect(answer.contains("on \(SchedulesToolHarness.machineName) (this Mac)"), "\(answer)")
        await harness.tearDown()
    }

    @Test("the list never shows the id of this Mac")
    func listHidesTheMachineID() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("list schedules")

        #expect(!answer.contains(SchedulesToolHarness.machine))
        await harness.tearDown()
    }

    @Test("a schedule of another Mac shows on another Mac, with the one call that moves it")
    func otherMacShowsTheMove() async throws {
        let harness = try await SchedulesToolHarness.make(holding: Self.otherLines)

        let answer = try await harness.perform("list schedules")

        #expect(answer.contains("on another Mac"), "\(answer)")
        #expect(answer.contains(Self.moveCall), "\(answer)")
        await harness.tearDown()
    }

    @Test("a schedule of another Mac shows the state OTHER_MACHINE")
    func otherMacShowsItsState() async throws {
        let harness = try await SchedulesToolHarness.make(holding: Self.otherLines)

        let answer = try await harness.perform("list schedules")

        #expect(answer.contains("state: OTHER_MACHINE"), "\(answer)")
        await harness.tearDown()
    }

    @Test("the filter state:OTHER_MACHINE keeps the schedules of another Mac")
    func filterKeepsOtherMac() async throws {
        let harness = try await SchedulesToolHarness.make([
            ScheduleFixture.documentPath(of: "elsewhere"): ScheduleFixture.text(Self.otherLines),
            ScheduleFixture.documentPath(of: "here"): ScheduleFixture.text(SchedulesToolHarness.ownLines)
        ])

        let answer = try await harness.perform("list schedules", ["filter": "state:OTHER_MACHINE"])

        #expect(answer.contains("- elsewhere"), "\(answer)")
        #expect(!answer.contains("- here"), "\(answer)")
        await harness.tearDown()
    }

    @Test("a schedule with no machine shows why no Mac fires it")
    func unassignedShowsTheReason() async throws {
        let harness = try await SchedulesToolHarness.make(holding: Self.unassignedLines)

        let answer = try await harness.perform("list schedules")

        #expect(answer.contains(ScheduleState.unassignedReason), "\(answer)")
        await harness.tearDown()
    }

    @Test("a schedule file that did not load stays in the list, with its reason")
    func failedFileStaysInTheList() async throws {
        let harness = try await SchedulesToolHarness.make(holding: ["title: no schedule key"])

        let answer = try await harness.perform("list schedules")

        #expect(answer.contains("- \(ScheduleFixture.id): this file did not load, because "), "\(answer)")
        await harness.tearDown()
    }

    @Test("list schedules gives pages of 10, and the cursor of the next page")
    func pagesOfTen() async throws {
        let overPage = 11
        let files = Dictionary(
            uniqueKeysWithValues: (1...overPage).map { number in
                (ScheduleFixture.documentPath(of: "s\(number)"), ScheduleFixture.text(SchedulesToolHarness.ownLines))
            })
        let harness = try await SchedulesToolHarness.make(files)

        let answer = try await harness.perform("list schedules")

        #expect(answer.components(separatedBy: "\n- ").count == 10, "\(answer)")
        #expect(answer.contains("nextCursor:"), "\(answer)")
        await harness.tearDown()
    }

    @Test("a filter keeps the schedules that pass it")
    func filterKeepsMatches() async throws {
        let harness = try await SchedulesToolHarness.make([
            ScheduleFixture.documentPath(of: "tagged"): ScheduleFixture.text(SchedulesToolHarness.ownLines + ["tags: [report]"]),
            ScheduleFixture.documentPath(of: "plain"): ScheduleFixture.text(SchedulesToolHarness.ownLines)
        ])

        let answer = try await harness.perform("list schedules", ["filter": "#report"])

        #expect(answer.contains("- tagged"), "\(answer)")
        #expect(!answer.contains("- plain"), "\(answer)")
        await harness.tearDown()
    }

    /// The files of a schedule of the agent `reviewer`, whose display name is
    /// `Code Reviewer`, and of a schedule of the default agent.
    private static let agentReferenceFiles = [
        "agents/reviewer/AGENT.md": "---\nname: Code Reviewer\ndescription: Reviews code.\n---\nReview the code.",
        ScheduleFixture.documentPath(of: "review"): ScheduleFixture.text(SchedulesToolHarness.ownLines + ["agent: reviewer"]),
        ScheduleFixture.documentPath(of: "plain"): ScheduleFixture.text(SchedulesToolHarness.ownLines)
    ]

    @Test(
        "a filter finds a schedule by its agent: agent.id, agent.name, and agent with the name or the id",
        arguments: ["agent.id:reviewer", "agent.name:\"Code Reviewer\"", "agent:reviewer", "agent:\"Code Reviewer\""])
    func filterFindsTheAgentOfASchedule(filter: String) async throws {
        let harness = try await SchedulesToolHarness.make(Self.agentReferenceFiles)

        let answer = try await harness.perform("list schedules", ["filter": filter])

        #expect(answer.contains("- review"), "\(answer)")
        #expect(!answer.contains("- plain"), "\(answer)")
        await harness.tearDown()
    }

    @Test("a filter finds a schedule by its id and by its name", arguments: ["id:review", "name:review"])
    func filterFindsAScheduleByIDAndName(filter: String) async throws {
        let harness = try await SchedulesToolHarness.make(Self.agentReferenceFiles)

        let answer = try await harness.perform("list schedules", ["filter": filter])

        #expect(answer.contains("- review"), "\(answer)")
        #expect(!answer.contains("- plain"), "\(answer)")
        await harness.tearDown()
    }

    // MARK: - show schedule

    @Test("show schedule gives the state of the scheduler of this Mac")
    func showGivesTheState() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("show schedule", ["id": ScheduleFixture.id])

        for line in [
            "state: ACTIVE", "nextFiring: 2027-01-15T09:00:00Z", "lastFiring: none", "lastResult: none",
            "runCount: 0", "skippedCount: 0", "missedCount: 0", "machine: on Studio (this Mac)"
        ] {
            #expect(answer.contains(line), "\(line) is not in: \(answer)")
        }
        await harness.tearDown()
    }

    @Test("show schedule gives the end reason of an ended schedule")
    func showGivesTheEndReason() async throws {
        var record = ScheduleRecord(id: ScheduleFixture.id, created: SchedulesToolHarness.start)
        record.runCount = 1
        let harness = try await SchedulesToolHarness.make(
            [ScheduleFixture.documentPath(): ScheduleFixture.text(SchedulesToolHarness.ownLines + ["count: 1"])],
            records: [record])

        let answer = try await harness.perform("show schedule", ["id": ScheduleFixture.id])

        #expect(answer.contains("state: ENDED"), "\(answer)")
        #expect(answer.contains("endReason: it ran its 'count' of 1 firing"), "\(answer)")
        await harness.tearDown()
    }

    @Test("show schedule of a file that did not load says why")
    func showGivesTheLoadFailure() async throws {
        let harness = try await SchedulesToolHarness.make(holding: ["title: no schedule key"])

        let answer = try await harness.perform("show schedule", ["id": ScheduleFixture.id])

        #expect(answer.contains("this file did not load, because "), "\(answer)")
        await harness.tearDown()
    }

    @Test("show schedule of an unknown id gives the corrective of the writer")
    func showUnknownID() async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = try await harness.perform("show schedule", ["id": "nothing"])

        #expect(answer.contains("The schedule 'nothing' does not exist"), "\(answer)")
        await harness.tearDown()
    }

    @Test("show schedule with a blank id gives the one corrective of a blank id")
    func showBlankID() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("show schedule", ["id": "  "])

        #expect(answer == AgentsToolText.blankID)
        await harness.tearDown()
    }

    @Test("show schedule with no id gives the first page of list schedules")
    func showWithNoIDGivesTheFirstPage() async throws {
        let harness = try await SchedulesToolHarness.make([
            ScheduleFixture.documentPath(of: "first"): ScheduleFixture.text(SchedulesToolHarness.ownLines),
            ScheduleFixture.documentPath(of: "second"): ScheduleFixture.text(SchedulesToolHarness.ownLines)
        ])

        let shown = try await harness.perform("show schedule")

        #expect(try await shown == harness.perform("list schedules"))
        await harness.tearDown()
    }

    // MARK: - search schedules

    @Test("search schedules finds a schedule by a word of its title, and find is the same search")
    func searchFindsByTitle() async throws {
        let harness = try await SchedulesToolHarness.make([
            ScheduleFixture.documentPath(of: "report"):
                ScheduleFixture.text(SchedulesToolHarness.ownLines + ["title: Weekly invoices"]),
            ScheduleFixture.documentPath(of: "other"): ScheduleFixture.text(SchedulesToolHarness.ownLines)
        ])

        let searched = try await harness.perform("search schedules", ["query": "invoices"])
        let found = try await harness.perform("find schedules", ["query": "invoices"])

        #expect(searched.contains("- report"), "\(searched)")
        #expect(found == searched)
        await harness.tearDown()
    }

    @Test("a search that names the Trash gives the corrective of the Trash, with the list of the group schedules")
    func searchOfTheTrash() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("search schedules", ["query": "is:trashed"])

        #expect(ToolErrorAnswer(answer)?.correction == Trash.searchCorrective(group: "schedules"), "\(answer)")
        await harness.tearDown()
    }

    // MARK: - list diagnostics

    @Test("list diagnostics names the schedule and the file of each finding")
    func diagnosticsNameTheSchedule() async throws {
        let harness = try await SchedulesToolHarness.make(holding: ["title: no schedule key"])

        let answer = try await harness.perform("list diagnostics")

        #expect(answer.contains("- ERROR MISSING_SCHEDULE:"), "\(answer)")
        #expect(answer.contains("schedule `\(ScheduleFixture.id)`"), "\(answer)")
        await harness.tearDown()
    }
}
