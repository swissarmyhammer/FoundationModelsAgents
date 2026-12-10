import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Pins the move of a schedule to a Mac: each write of `machine` also writes
/// the display key `machineName` of the target Mac, `updateSchedule` takes
/// `this` or the id of a Mac of `machines`, and another id is refused. A
/// schedule of another Mac shows `on another Mac (<name>)` when the name is
/// known.
@Suite("The move of a schedule to a Mac")
struct ScheduleMachineMoveTests {
    /// The id of another Mac.
    private static let otherMachine = "other-mac-hash"

    /// The name of the other Mac in its machines file.
    private static let otherName = "MacBook Air"

    /// The `machineName` line of this Mac, as the file holds it.
    private static let thisNameLine = "machineName: \(SchedulesToolHarness.machineName)"

    /// The fields of a new schedule of `add schedule`.
    private static var newFields: [String: Any] {
        ["id": ScheduleFixture.id, "schedule": ScheduleFixture.cron, "prompt": "Write the report.", "timeZone": "UTC"]
    }

    /// The machines file of the other Mac, by its path in the user layer.
    private static var otherMachinesFile: [String: String] {
        ["\(ScheduleMachineFiles.folderName)/\(otherMachine).json": #"{ "name": "\#(otherName)" }"#]
    }

    /// The input of `updateSchedule` that moves the schedule of the fixture.
    ///
    /// - Parameter machine: The value of `machine`.
    /// - Returns: The input.
    private static func moveInput(to machine: String) -> [String: Map] {
        ["id": .string(ScheduleFixture.id), "machine": .string(machine)]
    }

    // MARK: - machineName with machine

    @Test("add schedule writes the name of this Mac as machineName")
    func addWritesTheNameOfThisMac() async throws {
        let harness = try await SchedulesToolHarness.make()

        _ = try await harness.perform("add schedule", Self.newFields)
        let text = try harness.userText()
        await harness.tearDown()

        #expect(text.contains(Self.thisNameLine), "\(text)")
    }

    @Test("updateSchedule with machine this writes the name of this Mac as machineName")
    func moveHereWritesTheNameOfThisMac() async throws {
        let fixture = try await SchedulesGraphFixture.make(
            holding: [ScheduleFixture.scheduleLine, "machine: \(Self.otherMachine)", "machineName: \(Self.otherName)"])

        _ = try await fixture.mutate("updateSchedule", Self.moveInput(to: ScheduleDefinitionRules.thisMachineWord))
        let text = try fixture.harness.userText()
        await fixture.tearDown()

        #expect(text.contains(Self.thisNameLine), "\(text)")
    }

    @Test("updateSchedule with the id of a Mac of a machines file moves the schedule there, with its name")
    func moveToAnotherMacById() async throws {
        let fixture = try await SchedulesGraphFixture.make(
            Self.otherMachinesFile.merging(
                [ScheduleFixture.documentPath(): ScheduleFixture.text(SchedulesToolHarness.ownLines)]) { $1 })

        let reply = try await fixture.mutate("updateSchedule", Self.moveInput(to: Self.otherMachine))
        let definition = fixture.harness.registry.scheduleCatalog().definition(named: ScheduleFixture.id)
        await fixture.tearDown()

        #expect(
            [definition?.machine, definition?.machineName] == [Self.otherMachine, Self.otherName], "\(reply.text)")
    }

    @Test("a move to a Mac with no known name removes the machineName of the old Mac")
    func moveToAnUnnamedMacRemovesTheOldName() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            ScheduleFixture.documentPath(): ScheduleFixture.text(SchedulesToolHarness.ownLines + [Self.thisNameLine]),
            ScheduleFixture.documentPath(of: "other-report"): ScheduleFixture.text(
                [ScheduleFixture.scheduleLine, "machine: \(Self.otherMachine)"])
        ])

        _ = try await fixture.mutate("updateSchedule", Self.moveInput(to: Self.otherMachine))
        let text = try fixture.harness.userText()
        await fixture.tearDown()

        #expect(!text.contains("machineName"), "\(text)")
    }

    @Test("an edit that removes machine also removes machineName")
    func removingMachineRemovesTheName() async throws {
        let harness = try await SchedulesToolHarness.make(holding: SchedulesToolHarness.ownLines + [Self.thisNameLine])

        _ = try await harness.perform("edit schedule", ["id": ScheduleFixture.id, "removing": ["machine"]])
        let text = try harness.userText()
        await harness.tearDown()

        #expect(!text.contains("machineName"), "\(text)")
    }

    // MARK: - The refusal

    @Test("updateSchedule with an id that no Mac of machines has gives INVALID_SCHEDULE")
    func unknownIdIsRefused() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let reply = try await fixture.mutate("updateSchedule", Self.moveInput(to: "unknown-mac-hash"))
        await fixture.tearDown()

        #expect(reply.codes == ["INVALID_SCHEDULE"], "\(reply.text)")
    }

    @Test("the correction of an unknown Mac names the query machines")
    func unknownIdCorrectionNamesMachines() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let reply = try await fixture.mutate("updateSchedule", Self.moveInput(to: "unknown-mac-hash"))
        await fixture.tearDown()

        #expect(reply.corrections.first??.contains("`machines`") == true, "\(reply.text)")
    }

    // MARK: - The text of another Mac

    @Test("the machine of a schedule of another Mac with a known name is on another Mac (<name>)")
    func machineTextNamesTheOtherMac() async throws {
        let fixture = try await SchedulesGraphFixture.make(
            Self.otherMachinesFile.merging([
                ScheduleFixture.documentPath(): ScheduleFixture.text(
                    [ScheduleFixture.scheduleLine, "machine: \(Self.otherMachine)"])
            ]) { $1 })

        let schedule = try await fixture.schedule().object("schedule")
        await fixture.tearDown()

        #expect(schedule["machine"] as? String == "on another Mac (\(Self.otherName))")
    }

    @Test("the machineReason of the scheduler for a schedule of another Mac names its machineName")
    func machineReasonNamesTheOtherMac() async throws {
        let harness = try await SchedulesToolHarness.make(
            holding: [ScheduleFixture.scheduleLine, "machine: \(Self.otherMachine)", "machineName: \(Self.otherName)"])

        let state = await harness.runner.state(of: ScheduleFixture.id)
        await harness.tearDown()

        #expect(state?.machineReason == "on another Mac (\(Self.otherName))")
    }
}
