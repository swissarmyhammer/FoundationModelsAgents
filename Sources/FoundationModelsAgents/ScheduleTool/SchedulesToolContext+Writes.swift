import Foundation
import FoundationModelsExtras

// The steps that the operations of the `schedules` tool and the mutations of
// the `schedules` endpoint share: read the catalog with the state of this
// Mac, read the `machine` value of a call, and run one write of
// `ScheduleWriter` with the reload of the registry and a pass of the
// scheduler. Thus a verb of the tool and its mutation write the same files.

extension SchedulesToolContext {
    /// The catalog of the schedules of the registry now.
    var catalog: ScheduleCatalog {
        registry.scheduleCatalog()
    }

    /// Gives the view of one schedule that loaded, with the state of the
    /// scheduler of this Mac.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The view, or `nil` when no schedule that loaded has the id.
    func view(of id: String) async -> ScheduleItemView? {
        let catalog = catalog
        guard let definition = catalog.definition(named: id) else {
            return nil
        }
        return ScheduleItemView(
            definition, state: await runner.state(of: id), machines: machineList(of: catalog), in: self)
    }

    /// Gives the list of the Macs of the user now: this Mac, the machines
    /// files of the user layer, and the Macs of the schedule files of a
    /// catalog.
    ///
    /// - Parameter catalog: The catalog whose schedule files give Macs. The
    ///   default is the catalog of the registry now.
    /// - Returns: The list, with a problem for each source that did not
    ///   read.
    func machineList(of catalog: ScheduleCatalog? = nil) -> ScheduleMachineList {
        ScheduleMachineList(
            thisMac: machine, named: machineName, files: ScheduleMachineFiles.read(in: registry.localLayers),
            definitions: (catalog ?? self.catalog).definitions)
    }

    /// Gives the line of one schedule now: the line of a schedule that
    /// loaded, or of a file that did not load.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The line, or `nil` when no file has the id.
    func line(of id: String) async -> String? {
        if let view = await view(of: id) {
            return SchedulesToolText.line(of: view)
        }
        return ScheduleLoadFailure.of(id, in: catalog).map(SchedulesToolText.line(of:))
    }

    /// Gives the corrective for an id that names no schedule that loaded: the
    /// `toolAnswer` of ``ScheduleInputRefusal/notLoaded(id:reason:file:)``
    /// for a file that did not load, or of the not-found error of the writer.
    ///
    /// - Parameter id: The id of the call.
    /// - Returns: The corrective.
    func missing(_ id: String) -> AgentsToolAnswer {
        if let failure = ScheduleLoadFailure.of(id, in: catalog) {
            let refusal = ScheduleInputRefusal.notLoaded(
                id: id, reason: failure.skip.message, file: failure.skip.provenance.url.path)
            return .corrective(refusal.toolAnswer)
        }
        return .corrective(ScheduleWriterError.notFound(id: id, layer: nil, existsIn: []).toolAnswer)
    }

    /// Reads the `machine` value of a call: the Mac that the call moves a
    /// schedule to. The word `this` is this Mac. The id of a Mac of the list
    /// of the Macs (``machineList(of:)``, the query `machines`) is that Mac.
    /// Each other value is refused, because a model cannot know the id of a
    /// Mac.
    ///
    /// - Parameter value: The value of the call, or `nil`.
    /// - Returns: The Mac, with its id to write as `machine` and its name to
    ///   write as `machineName`, or `nil` for no value.
    /// - Throws: The corrective of a value that names no Mac of the list.
    func machine(given value: String?) throws(ScheduleInputRefusal) -> ScheduleMachine? {
        guard let value = ScheduleDefinitionRules.given(value) else {
            return nil
        }
        let id = value.lowercased() == ScheduleDefinitionRules.thisMachineWord ? machine : value
        guard let target = machineList().machine(id: id) else {
            throw .unknownMachine(value)
        }
        return target
    }

    /// Runs the write of a request, then reloads the registry and makes a
    /// pass of the scheduler of this Mac when the write changed a file.
    ///
    /// - Parameter request: The write.
    /// - Returns: The layer of the write and each file that it changed.
    /// - Throws: The ``ScheduleWriterError`` of a refused write, or the error
    ///   of ``AgentRegistry/reload()``.
    func perform(_ request: ScheduleWriteRequest) async throws -> ScheduleWriteOutcome {
        let writer = writer
        let target = request.layer ?? writer.layers(holding: request.id).last ?? .user
        let changed = try request.write(writer)
        if !changed.isEmpty {
            try await registry.reload()
            await runner.tick()
        }
        return ScheduleWriteOutcome(layer: target, changed: changed)
    }

    /// Runs the write of a request (``perform(_:)``), and gives the answer of
    /// the tool with the line of the schedule after the write.
    ///
    /// - Parameter request: The write.
    /// - Returns: The answer, or the corrective of a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func write(_ request: ScheduleWriteRequest) async throws -> AgentsToolAnswer {
        let outcome: ScheduleWriteOutcome
        do {
            outcome = try await perform(request)
        } catch let error as ScheduleWriterError {
            return .corrective(error.toolAnswer)
        }
        let id = request.id
        if outcome.changed.isEmpty, let unchanged = request.unchanged {
            return .success(AgentsToolWriteText.joined([unchanged] + [await line(of: id)].compactMap(\.self)))
        }
        return .success(
            SchedulesToolText.written(
                request.sentence, id: id, layer: outcome.layer, changed: outcome.changed, line: await line(of: id)))
    }
}

/// One write of a schedule file: the work of a write verb of the `schedules`
/// tool, and of the mutation that does the same work.
struct ScheduleWriteRequest {
    /// The id of the schedule.
    let id: String

    /// The first sentence of the answer of the tool for a write that changed
    /// a file.
    let sentence: AgentsToolWriteText.Sentence

    /// The layer of the write, or `nil` for the highest layer that holds the
    /// schedule.
    var layer: AgentWriteLayer?

    /// The answer of the tool when the write changed no file, or `nil` for a
    /// write that always changes a file.
    var unchanged: String?

    /// The write. It gives each file that it changed.
    let write: (ScheduleWriter) throws(ScheduleWriterError) -> [URL]
}

/// What one write of a ``ScheduleWriteRequest`` did.
struct ScheduleWriteOutcome {
    /// The layer of the write.
    let layer: AgentWriteLayer

    /// Each file that the write changed. Empty when the write changed no
    /// file.
    let changed: [URL]
}

/// A value of a call that the `schedules` tool and the `schedules` endpoint
/// refuse before a write: a `machine` that names no known Mac, or a `layer`
/// that names no write layer. The tool also refuses an `id` whose file did
/// not load. It is one two-part error (Extras `docs/SHARED-SURFACES.md`, "The
/// two-part error") with the code `INVALID_SCHEDULE`.
enum ScheduleInputRefusal: CodedError, Equatable {
    /// The `machine` value names no known Mac.
    case unknownMachine(String)

    /// The `layer` value names no write layer.
    case invalidLayer(String)

    /// The `id` value names a schedule file that did not load. `reason` is
    /// the text of the first skip of the file, and `file` is its path.
    case notLoaded(id: String, reason: String, file: String)

    /// The code of the refusal: `INVALID_SCHEDULE`.
    var code: String {
        SchedulesAliases.schedule.errorCodes.invalid
    }

    /// The text for a person: what is wrong.
    var message: String {
        switch self {
        case .unknownMachine(let value): "“\(value)” isn’t a known Mac."
        case .invalidLayer(let name): "“\(name)” isn’t a layer that can be changed."
        case .notLoaded(let id, _, _): "The schedule “\(id)” couldn’t be loaded."
        }
    }

    /// The text for a model: what is wrong, and how to correct the call.
    var correction: String? {
        switch self {
        case .unknownMachine(let value): SchedulesToolText.unknownMachine(value)
        case .invalidLayer(let name): AgentsToolWriteText.invalidLayer(name)
        case .notLoaded(let id, let reason, let file):
            "The schedule `\(id)`: " + SchedulesToolText.didNotLoad(reason: reason, file: file)
        }
    }
}
