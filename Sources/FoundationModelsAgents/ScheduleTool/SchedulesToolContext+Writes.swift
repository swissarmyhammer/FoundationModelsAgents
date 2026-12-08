import Foundation
import FoundationModelsExtras

// The steps that the operations of the `schedules` tool share: read the
// catalog with the state of this Mac, read the `machine` value of a call, and
// run one write of `ScheduleWriter` with the reload of the registry and a pass
// of the scheduler.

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
        guard let definition = catalog.definition(named: id) else {
            return nil
        }
        return ScheduleItemView(definition, state: await runner.state(of: id), in: self)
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
    /// reason of a file that did not load, or the not-found text of the
    /// writer.
    ///
    /// - Parameter id: The id of the call.
    /// - Returns: The corrective.
    func missing(_ id: String) -> AgentsToolAnswer {
        if let failure = ScheduleLoadFailure.of(id, in: catalog) {
            return .corrective("The schedule `\(id)`: " + SchedulesToolText.didNotLoad(failure))
        }
        return .corrective(SchedulesToolText.refusal(of: .notFound(id: id, layer: nil, existsIn: [])))
    }

    /// Reads the `machine` value of a call. The word `this` is the id of this
    /// Mac. An id that a schedule of the catalog has, or the id of this Mac,
    /// stays: it moves a schedule to that Mac. Each other value is refused,
    /// because a model cannot know the id of a Mac.
    ///
    /// - Parameter value: The value of the call, or `nil`.
    /// - Returns: The id to write, or `nil` for no value; or the corrective.
    func machine(given value: String?) -> Result<String?, MachineRefusal> {
        guard let value = ScheduleDefinitionRules.given(value) else {
            return .success(nil)
        }
        if value.lowercased() == ScheduleDefinitionRules.thisMachineWord {
            return .success(machine)
        }
        let known = Set(catalog.definitions.compactMap(\.machine)).union([machine])
        guard known.contains(value) else {
            return .failure(MachineRefusal(text: SchedulesToolText.unknownMachine(value)))
        }
        return .success(value)
    }

    /// Runs one write of the writer, reloads the registry, makes a pass of
    /// the scheduler of this Mac, and gives the answer with the line of the
    /// schedule after the write.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - sentence: The first sentence of a write that changed a file.
    ///   - layer: The layer of the write, or `nil` for the highest layer that
    ///     holds the schedule.
    ///   - unchanged: The answer when the write changed no file, or `nil` for
    ///     a write that always changes a file.
    ///   - write: The write. It gives each file that it changed.
    /// - Returns: The answer, or the corrective of a refused write.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func write(
        _ id: String, _ sentence: AgentsToolWriteText.Sentence, layer: AgentWriteLayer? = nil,
        unchanged: String? = nil, _ write: (ScheduleWriter) throws(ScheduleWriterError) -> [URL]
    ) async throws -> AgentsToolAnswer {
        let writer = writer
        let target = layer ?? writer.layers(holding: id).last ?? .user
        let changed: [URL]
        do {
            changed = try write(writer)
        } catch {
            return .corrective(SchedulesToolText.refusal(of: error))
        }
        if changed.isEmpty, let unchanged {
            return .success(AgentsToolWriteText.joined([unchanged] + [await line(of: id)].compactMap(\.self)))
        }
        try await registry.reload()
        await runner.tick()
        return .success(
            SchedulesToolText.written(sentence, id: id, layer: target, changed: changed, line: await line(of: id)))
    }
}

/// A `machine` value that the tool refuses, with its corrective.
struct MachineRefusal: Error {
    /// The corrective.
    let text: String
}
