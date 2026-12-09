import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the write operations of the `schedules` tool: `add schedule`,
/// `edit schedule`, `enable schedule`, `disable schedule`, `tag schedule`,
/// `untag schedule` and `start schedule`. Each write goes to the writer of the
/// schedule files, and the answer shows the state of the scheduler of this
/// Mac after the write.
@Suite("Schedules tool writes")
struct SchedulesToolWriteTests {
    /// The fields of a new schedule.
    private static var newFields: [String: Any] {
        ["id": ScheduleFixture.id, "schedule": ScheduleFixture.cron, "prompt": "Write the report.", "timeZone": "UTC"]
    }

    /// The `machine` line of this Mac, as the file holds it.
    private static let thisMachineLine = "machine: \(SchedulesToolHarness.machine)"

    // MARK: - add schedule

    @Test("add schedule from a session writes this Mac and the folder of the session in the user layer")
    func addGivesThisMacAndTheFolder() async throws {
        let harness = try await SchedulesToolHarness.make()

        _ = try await harness.perform("add schedule", Self.newFields)

        let text = try harness.userText()
        #expect(text.contains(Self.thisMachineLine), "\(text)")
        #expect(text.contains("folder: \(SchedulesToolHarness.sessionFolder.path)"), "\(text)")
        await harness.tearDown()
    }

    @Test("the answer of add schedule names this Mac by its display name, never by its id")
    func addAnswerNamesTheMac() async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = try await harness.perform("add schedule", Self.newFields)

        #expect(answer.contains("on \(SchedulesToolHarness.machineName) (this Mac)"), "\(answer)")
        #expect(!answer.contains(SchedulesToolHarness.machine), "\(answer)")
        await harness.tearDown()
    }

    @Test("add schedule to the project layer writes no folder: the schedule starts in its project folder")
    func addToTheProjectLayer() async throws {
        let harness = try await SchedulesToolHarness.make()

        _ = try await harness.perform("add schedule", Self.newFields.merging(["layer": "project"]) { $1 })

        let text = try harness.project.text(at: ScheduleFixture.documentPath())
        #expect(!text.contains("folder:"), "\(text)")
        await harness.tearDown()
    }

    @Test("add schedule with machine: this writes the id of this Mac")
    func addWithTheWordThis() async throws {
        let harness = try await SchedulesToolHarness.make()

        _ = try await harness.perform("add schedule", Self.newFields.merging(["machine": "this"]) { $1 })

        #expect(try harness.userText().contains(Self.thisMachineLine))
        await harness.tearDown()
    }

    @Test("a machine that is not the word this or the id of a Mac is refused, and no file is written")
    func addWithAMacName() async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = try await harness.perform("add schedule", Self.newFields.merging(["machine": "my laptop"]) { $1 })

        #expect(ToolErrorAnswer(answer)?.correction?.contains("Give \"this\" for this Mac") == true, "\(answer)")
        #expect(!FileManager.default.fileExists(atPath: harness.user.root.appending(path: "schedules").path))
        await harness.tearDown()
    }

    // MARK: - edit schedule

    @Test("edit schedule with machine: this moves a schedule of another Mac to this Mac")
    func editMovesToThisMac() async throws {
        let harness = try await SchedulesToolHarness.make(holding: [ScheduleFixture.scheduleLine, "machine: other"])

        let answer = try await harness.perform("edit schedule", ["id": ScheduleFixture.id, "machine": "this"])

        #expect(try harness.userText().contains(Self.thisMachineLine))
        #expect(answer.contains("on \(SchedulesToolHarness.machineName) (this Mac)"), "\(answer)")
        await harness.tearDown()
    }

    @Test("edit schedule with machine: this corrects a hand-written machine: this, and the schedule loads")
    func editCorrectsTheWord() async throws {
        let harness = try await SchedulesToolHarness.make(holding: [ScheduleFixture.scheduleLine, "machine: this"])

        _ = try await harness.perform("edit schedule", ["id": ScheduleFixture.id, "machine": "this"])

        #expect(harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id)?.machine
            == SchedulesToolHarness.machine)
        await harness.tearDown()
    }

    @Test("edit schedule with removing removes a key")
    func editRemovesAKey() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines + ["count: 4"])

        _ = try await harness.perform("edit schedule", ["id": ScheduleFixture.id, "removing": ["count"]])

        #expect(!(try harness.userText().contains("count:")))
        await harness.tearDown()
    }

    @Test("edit schedule cannot remove schedule")
    func editCannotRemoveTheSchedule() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("edit schedule", ["id": ScheduleFixture.id, "removing": ["schedule"]])

        #expect(answer.contains("The key 'schedule' cannot be removed"), "\(answer)")
        await harness.tearDown()
    }

    @Test("an edit never turns a paused schedule on by itself")
    func editKeepsAPausedSchedulePaused() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines + ["enabled: false"])

        _ = try await harness.perform("edit schedule", ["id": ScheduleFixture.id, "title": "New title"])

        #expect(try harness.userText().contains("enabled: false"))
        await harness.tearDown()
    }

    // MARK: - enable and disable

    @Test("enable schedule turns a paused schedule on, and the answer shows it active")
    func enableTurnsOn() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines + ["enabled: false"])

        let answer = try await harness.perform("enable schedule", ["id": ScheduleFixture.id])

        #expect(try harness.userText().contains("enabled: true"))
        #expect(answer.contains("state: ACTIVE"), "\(answer)")
        await harness.tearDown()
    }

    @Test("enable schedule is refused when the record of this Mac shows the count reached, and no file changes")
    func enableRefusesACountEnd() async throws {
        var record = ScheduleRecord(id: ScheduleFixture.id, created: SchedulesToolHarness.start)
        record.runCount = 1
        let lines = SchedulesToolHarness.ownLines + ["count: 1", "enabled: false"]
        let harness = try await SchedulesToolHarness.make(
            [ScheduleFixture.documentPath(): ScheduleFixture.text(lines)], records: [record])
        let before = try harness.userText()

        let answer = try await harness.perform("enable schedule", ["id": ScheduleFixture.id])

        #expect(answer.contains("it ran its 'count' of 1 firing"), "\(answer)")
        #expect(answer.contains("give a larger 'count', or remove 'count'"), "\(answer)")
        #expect(try harness.userText() == before)
        await harness.tearDown()
    }

    @Test("resume schedule is enable schedule")
    func resumeIsEnable() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines + ["enabled: false"])

        _ = try await harness.perform("resume schedule", ["id": ScheduleFixture.id])

        #expect(try harness.userText().contains("enabled: true"))
        await harness.tearDown()
    }

    @Test("disable schedule turns a schedule off, and pause schedule is the same")
    func disableTurnsOff() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("pause schedule", ["id": ScheduleFixture.id])

        #expect(try harness.userText().contains("enabled: false"))
        #expect(answer.contains("state: PAUSED"), "\(answer)")
        await harness.tearDown()
    }

    // MARK: - tags

    @Test("tag schedule adds a tag to the file, and label is the same")
    func tagAddsATag() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        _ = try await harness.perform("label schedule", ["id": ScheduleFixture.id, "tags": ["report"]])

        #expect(harness.registry.scheduleCatalog().tags(of: ScheduleFixture.id) == ["report"])
        await harness.tearDown()
    }

    @Test("untag schedule removes a tag, and unlabel is the same")
    func untagRemovesATag() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines + ["tags: [report]"])

        _ = try await harness.perform("unlabel schedule", ["id": ScheduleFixture.id, "tag": ["report"]])

        #expect(harness.registry.scheduleCatalog().tags(of: ScheduleFixture.id).isEmpty)
        await harness.tearDown()
    }

    // MARK: - start schedule

    @Test("start schedule fires a schedule of this Mac now, and run is the same")
    func startFiresNow() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines)

        let answer = try await harness.perform("run schedule", ["id": ScheduleFixture.id])

        #expect(harness.starter.firings == [RecordingFiringStarter.Firing(id: ScheduleFixture.id, number: 1)])
        #expect(answer.contains("firing 1"), "\(answer)")
        await harness.tearDown()
    }

    @Test("start schedule of a schedule of another Mac starts nothing, and names the one call that moves it")
    func startOfAnotherMac() async throws {
        let harness = try await SchedulesToolHarness.make(holding: [ScheduleFixture.scheduleLine, "machine: other"])

        let answer = try await harness.perform("start schedule", ["id": ScheduleFixture.id])

        #expect(harness.starter.firings.isEmpty)
        #expect(ToolErrorAnswer(answer)?.correction?.contains("machine: \"this\"") == true, "\(answer)")
        await harness.tearDown()
    }

    // MARK: - no op

    @Test("a call with no op writes nothing, also when its fields fit add schedule alone")
    func noOpWritesNothing() async throws {
        let harness = try await SchedulesToolHarness.make()

        _ = try await harness.performWithNoOp(Self.newFields.merging(["layer": "user"]) { $1 })

        #expect(!FileManager.default.fileExists(atPath: harness.user.root.appending(path: "schedules").path))
        await harness.tearDown()
    }
}
