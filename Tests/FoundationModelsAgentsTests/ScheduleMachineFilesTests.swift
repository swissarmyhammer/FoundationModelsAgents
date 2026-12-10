import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the machines files of the user layer: at ``ScheduleRunner/start()``,
/// each Mac writes only its own file `<user layer root>/_machines/<id>.json`,
/// which holds `{ "name": "<display name>" }`, with an atomic write.
@Suite("The machines files")
struct ScheduleMachineFilesTests {
    /// The id of this Mac.
    private static let machine = "this-mac-hash"

    /// The display name of this Mac.
    private static let machineName = "Studio"

    /// The id of the other Mac.
    private static let otherMachine = "other-mac-hash"

    /// The display name of the other Mac.
    private static let otherMachineName = "MacBook Air"

    /// The text of an old file of this Mac, before the start writes it
    /// again.
    private static let oldFileText = #"{ "name": "Old Studio" }"#

    /// Gives the file of a Mac in a layer, as the test expects it.
    ///
    /// - Parameters:
    ///   - id: The id of the Mac.
    ///   - layer: The user layer.
    /// - Returns: `<root>/_machines/<id>.json`.
    private static func file(of id: String, in layer: TemporaryLayer) -> URL {
        layer.root.appending(path: "\(ScheduleMachineFiles.folderName)/\(id).json", directoryHint: .notDirectory)
    }

    /// Gives the `name` of the JSON object of a file.
    ///
    /// - Parameter url: The file.
    /// - Returns: The name.
    /// - Throws: The error of the file system, or a failed requirement.
    private static func name(in url: URL) throws -> String? {
        let object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        return object["name"] as? String
    }

    /// Makes a runner of a Mac over a loaded registry of one user layer.
    ///
    /// - Parameters:
    ///   - layer: The user layer.
    ///   - id: The id of the Mac.
    ///   - name: The display name of the Mac.
    /// - Returns: The runner. It is not started.
    /// - Throws: The error of the load.
    private static func runner(over layer: TemporaryLayer, id: String, name: String) async throws -> ScheduleRunner {
        let registry = AgentRegistry(layers: [layer.userLayer], watchService: nil)
        try await registry.load()
        return ScheduleRunner(
            registry: registry, machine: id, machineName: name, store: InMemoryScheduleStateStore(),
            starter: RecordingFiringStarter(), clock: ManualScheduleClock(start: SchedulesToolHarness.start))
    }

    @Test("the folder of the machines files is never an agent id, and `machines` is free for an agent (D98 (b))")
    func folderIsNeverAnAgentID() {
        #expect(!AgentDefinitionRules.isValidID(ScheduleMachineFiles.folderName))
        #expect(AgentDefinitionRules.isValidID("machines"))
        #expect(!AgentDefinitionRules.isReservedID("machines"))
    }

    @Test("start writes the display name of this Mac into its own file of the user layer")
    func startWritesTheFileOfThisMac() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        let runner = try await Self.runner(over: layer, id: Self.machine, name: Self.machineName)

        try await runner.start()
        await runner.stop()

        #expect(try Self.name(in: Self.file(of: Self.machine, in: layer)) == Self.machineName)
    }

    @Test("start replaces the file of this Mac with an atomic write: a new file in place of the old one")
    func startReplacesTheFileAtomically() async throws {
        let layer = try TemporaryLayer.make(holding: ["\(ScheduleMachineFiles.folderName)/\(Self.machine).json": Self.oldFileText])
        defer { try? layer.delete() }
        let file = Self.file(of: Self.machine, in: layer)
        let oldNumber = try FileManager.default.attributesOfItem(atPath: file.path)[.systemFileNumber] as? Int
        let runner = try await Self.runner(over: layer, id: Self.machine, name: Self.machineName)

        try await runner.start()
        await runner.stop()

        let newNumber = try FileManager.default.attributesOfItem(atPath: file.path)[.systemFileNumber] as? Int
        #expect(newNumber != oldNumber)
    }

    @Test("the files of two Macs in one user layer do not overwrite each other")
    func twoMacsKeepTheirOwnFiles() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        let this = try await Self.runner(over: layer, id: Self.machine, name: Self.machineName)
        let other = try await Self.runner(over: layer, id: Self.otherMachine, name: Self.otherMachineName)

        try await this.start()
        try await other.start()
        await this.stop()
        await other.stop()

        #expect(
            [try Self.name(in: Self.file(of: Self.machine, in: layer)),
             try Self.name(in: Self.file(of: Self.otherMachine, in: layer))]
                == [Self.machineName, Self.otherMachineName])
    }

    @Test("a machines folder that cannot be made does not stop the start of the runner")
    func failedWriteStillStarts() async throws {
        let layer = try TemporaryLayer.make(holding: [
            "machines": "a file, not a folder",
            ScheduleFixture.documentPath(): ScheduleFixture.text(SchedulesToolHarness.ownLines)
        ])
        defer { try? layer.delete() }
        let runner = try await Self.runner(over: layer, id: SchedulesToolHarness.machine, name: Self.machineName)

        try await runner.start()
        let state = await runner.state(of: ScheduleFixture.id)
        await runner.stop()

        #expect(state?.state == .active)
    }
}
