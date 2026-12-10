import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins `Query.machines` and `Schedule.onMachine` of the `schedules`
/// endpoint: the list of the Macs of the user, from this Mac, the machines
/// files of the user layer, and the `machine` and `machineName` keys of the
/// schedule files. Each Mac is one entry: the name of its machines file wins,
/// then the name of the newest schedule file.
@Suite("The machines of the schedules endpoint")
struct SchedulesGraphMachinesTests {
    /// The query of each field of each Mac.
    private static let query = "{ machines { id name isThisMac lastSeen } }"

    /// The id of another Mac.
    private static let otherMachine = "other-mac-hash"

    /// The name of the other Mac in its machines file.
    private static let otherName = "MacBook Air"

    /// The name of the other Mac in a schedule file.
    private static let scheduleName = "Old MacBook"

    /// The id of the second schedule of the other Mac.
    private static let secondID = "weekly-report"

    /// The seconds from 1970 to a fixed modification time: 2027-01-15T08:00:00Z.
    private static let fixedSeconds: TimeInterval = 1_800_000_000

    /// The seconds between the older and the newer modification time: one
    /// hour.
    private static let hour: TimeInterval = 3_600

    /// A fixed modification time.
    private static let fixedTime = Date(timeIntervalSince1970: fixedSeconds)

    /// The path of the machines file of a Mac in the user layer.
    ///
    /// - Parameter id: The id of the Mac.
    /// - Returns: `_machines/<id>.json`.
    private static func machinesPath(of id: String) -> String {
        "\(ScheduleMachineFiles.folderName)/\(id).json"
    }

    /// The text of a machines file.
    ///
    /// - Parameter name: The display name of the Mac.
    /// - Returns: The JSON text.
    private static func machinesText(named name: String) -> String {
        #"{ "name": "\#(name)" }"#
    }

    /// The text of a schedule file of the other Mac.
    ///
    /// - Parameter name: The `machineName` of the file, or `nil` for none.
    /// - Returns: The text.
    private static func otherScheduleText(named name: String?) -> String {
        let nameLines = name.map { ["machineName: \($0)"] } ?? []
        return ScheduleFixture.text([ScheduleFixture.scheduleLine, "machine: \(otherMachine)"] + nameLines)
    }

    /// Sets the modification time of a file of the user layer.
    ///
    /// - Parameters:
    ///   - date: The time.
    ///   - path: The path of the file, relative to the root.
    ///   - fixture: The fixture.
    /// - Throws: The error of the file system.
    private static func setModified(
        _ date: Date, of path: String, in fixture: SchedulesGraphFixture
    ) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: date], ofItemAtPath: fixture.harness.user.root.appending(path: path).path)
    }

    /// Gives each Mac of a reply as one text: `<id>|<name>|<isThisMac>`.
    ///
    /// - Parameter reply: The reply of ``query``.
    /// - Returns: The texts, in the order of the list.
    /// - Throws: A failed requirement when the reply has no list.
    private static func rows(of reply: GraphQLReply) throws -> [String] {
        try reply.objects("machines").map { machine in
            "\(machine["id"] as? String ?? "-")|\(machine["name"] as? String ?? "-")|"
                + "\(machine["isThisMac"] as? Bool ?? false)"
        }
    }

    /// Gives the `lastSeen` of the Mac with an id.
    ///
    /// - Parameters:
    ///   - id: The id of the Mac.
    ///   - reply: The reply of ``query``.
    /// - Returns: The text, or `nil` when it is null.
    /// - Throws: A failed requirement when the reply has no such Mac.
    private static func lastSeen(of id: String, in reply: GraphQLReply) throws -> String? {
        let machine = try #require(try reply.objects("machines").first { $0["id"] as? String == id })
        return machine["lastSeen"] as? String
    }

    // MARK: - The list

    @Test("machines gives this Mac with the name of the host")
    func thisMac() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let rows = try Self.rows(of: try await fixture.run(Self.query))
        await fixture.tearDown()

        #expect(rows == ["\(SchedulesToolHarness.machine)|\(SchedulesToolHarness.machineName)|true"])
    }

    @Test("the lastSeen of this Mac is the modification time of its machines file")
    func lastSeenOfThisMac() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        try Self.setModified(Self.fixedTime, of: Self.machinesPath(of: SchedulesToolHarness.machine), in: fixture)

        let reply = try await fixture.run(Self.query)
        await fixture.tearDown()

        #expect(try Self.lastSeen(of: SchedulesToolHarness.machine, in: reply) == DateTime(Self.fixedTime).rfc3339)
    }

    @Test("the machines file of another Mac gives its id and its name after this Mac")
    func machinesFileOfAnotherMac() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            Self.machinesPath(of: Self.otherMachine): Self.machinesText(named: Self.otherName)
        ])

        let rows = try Self.rows(of: try await fixture.run(Self.query))
        await fixture.tearDown()

        #expect(rows.dropFirst() == ["\(Self.otherMachine)|\(Self.otherName)|false"])
    }

    @Test("the lastSeen of another Mac is the modification time of its machines file")
    func lastSeenOfAnotherMac() async throws {
        let path = Self.machinesPath(of: Self.otherMachine)
        let fixture = try await SchedulesGraphFixture.make([path: Self.machinesText(named: Self.otherName)])
        try Self.setModified(Self.fixedTime, of: path, in: fixture)

        let reply = try await fixture.run(Self.query)
        await fixture.tearDown()

        #expect(try Self.lastSeen(of: Self.otherMachine, in: reply) == DateTime(Self.fixedTime).rfc3339)
    }

    @Test("a schedule file of another Mac gives its machine and its machineName")
    func scheduleFileOfAnotherMac() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName)
        ])

        let rows = try Self.rows(of: try await fixture.run(Self.query))
        await fixture.tearDown()

        #expect(rows.dropFirst() == ["\(Self.otherMachine)|\(Self.scheduleName)|false"])
    }

    @Test("a Mac that only a schedule file names has no lastSeen")
    func noLastSeenFromAScheduleFile() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName)
        ])

        let reply = try await fixture.run(Self.query)
        await fixture.tearDown()

        #expect(try Self.lastSeen(of: Self.otherMachine, in: reply) == nil)
    }

    @Test("a Mac of a machines file and of a schedule file is one entry, with the name of its machines file")
    func machinesFileNameWins() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            Self.machinesPath(of: Self.otherMachine): Self.machinesText(named: Self.otherName),
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName)
        ])

        let rows = try Self.rows(of: try await fixture.run(Self.query))
        await fixture.tearDown()

        #expect(rows.dropFirst() == ["\(Self.otherMachine)|\(Self.otherName)|false"])
    }

    @Test("with no machines file, the name of the newest schedule file wins")
    func newestScheduleFileNameWins() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName),
            ScheduleFixture.documentPath(of: Self.secondID): Self.otherScheduleText(named: Self.otherName)
        ])
        try Self.setModified(Self.fixedTime, of: ScheduleFixture.documentPath(), in: fixture)
        try Self.setModified(
            Self.fixedTime.addingTimeInterval(Self.hour), of: ScheduleFixture.documentPath(of: Self.secondID),
            in: fixture)

        let rows = try Self.rows(of: try await fixture.run(Self.query))
        await fixture.tearDown()

        #expect(rows.dropFirst() == ["\(Self.otherMachine)|\(Self.otherName)|false"])
    }

    @Test("a schedule file with no machineName does not hide the name of an older schedule file")
    func namedScheduleFileWinsOverNewerUnnamedFile() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName),
            ScheduleFixture.documentPath(of: Self.secondID): Self.otherScheduleText(named: nil)
        ])
        try Self.setModified(Self.fixedTime, of: ScheduleFixture.documentPath(), in: fixture)
        try Self.setModified(
            Self.fixedTime.addingTimeInterval(Self.hour), of: ScheduleFixture.documentPath(of: Self.secondID),
            in: fixture)

        let rows = try Self.rows(of: try await fixture.run(Self.query))
        await fixture.tearDown()

        #expect(rows.dropFirst() == ["\(Self.otherMachine)|\(Self.scheduleName)|false"])
    }

    // MARK: - A machines file that does not read

    @Test("a machines file that does not decode gives a warning and the list from the other sources")
    func badMachinesFile() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            Self.machinesPath(of: Self.otherMachine): "not JSON",
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName)
        ])

        let reply = try await fixture.run(Self.query)
        await fixture.tearDown()

        #expect(try Self.rows(of: reply).dropFirst() == ["\(Self.otherMachine)|\(Self.scheduleName)|false"])
        #expect(reply.warnings.count == 1, "\(reply.text)")
    }

    @Test("a missing machines folder gives a warning and the list from the other sources")
    func missingMachinesFolder() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName)
        ])
        try fixture.harness.user.remove(ScheduleMachineFiles.folderName)

        let reply = try await fixture.run(Self.query)
        await fixture.tearDown()

        #expect(try Self.rows(of: reply).count == 2)
        #expect(reply.warnings.count == 1, "\(reply.text)")
    }

    // MARK: - onMachine

    @Test("onMachine of a schedule of another Mac is that Mac, with its name")
    func onMachineOfAnotherMac() async throws {
        let fixture = try await SchedulesGraphFixture.make([
            Self.machinesPath(of: Self.otherMachine): Self.machinesText(named: Self.otherName),
            ScheduleFixture.documentPath(): Self.otherScheduleText(named: Self.scheduleName)
        ])

        let reply = try await fixture.run(#"{ schedule(id: "\#(ScheduleFixture.id)") { onMachine { id name isThisMac } } }"#)
        await fixture.tearDown()

        let machine = try reply.object("schedule")["onMachine"] as? [String: Any]
        #expect(
            [machine?["id"] as? String, machine?["name"] as? String] == [Self.otherMachine, Self.otherName],
            "\(reply.text)")
    }

    @Test("onMachine of a schedule of this Mac is this Mac")
    func onMachineOfThisMac() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)

        let reply = try await fixture.run(#"{ schedule(id: "\#(ScheduleFixture.id)") { onMachine { isThisMac } } }"#)
        await fixture.tearDown()

        let machine = try reply.object("schedule")["onMachine"] as? [String: Any]
        #expect(machine?["isThisMac"] as? Bool == true, "\(reply.text)")
    }

    @Test("onMachine of a schedule that names no Mac is null")
    func onMachineOfNoMac() async throws {
        let fixture = try await SchedulesGraphFixture.make(holding: [ScheduleFixture.scheduleLine])

        let reply = try await fixture.run(#"{ schedule(id: "\#(ScheduleFixture.id)") { onMachine { id } } }"#)
        await fixture.tearDown()

        #expect(try reply.object("schedule")["onMachine"] is NSNull, "\(reply.text)")
    }
}
