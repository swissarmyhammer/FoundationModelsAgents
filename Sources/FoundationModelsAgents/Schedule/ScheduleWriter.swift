import Foundation
import FoundationModelsExtras

/// Adds, edits, removes, turns on and off, and tags the schedules of the
/// user layer or the project layer of an `AgentRegistry`:
/// `<layer root>/schedules/<id>/SCHEDULE.md`.
///
/// The writer finds the schedules of a layer with `ScheduleLayerScan`, the
/// scan of the schedule catalog. Thus only a layer with the source of an
/// ``AgentWriteLayer`` gets a write: a `.defaults` layer and a marketplace
/// layer never do. An add goes to the layer that the call names, the user
/// layer by default. Each other write goes to the layer that the call names,
/// or else to the write layer of the highest precedence that holds the
/// schedule.
///
/// Each write keeps the other keys of the file, their order, and its
/// comments (`ScheduleFileText`). The schedule reader then reads each new
/// file: a write that gives the file a new finding of the schedule rules is
/// refused. The one exception is the off advisory that a disable asks for.
///
/// The writer has no clock: each check against the current time takes it as
/// a parameter. A one-time `schedule` must be later than it, an `until` must
/// be later than it, and a schedule that has ended (``ScheduleEnd``) cannot be
/// turned on.
///
/// Each write and each delete is coordinated (`NSFileCoordinator`), thus a
/// sync engine sees the change. The writer does not reload: the caller calls
/// `AgentRegistry.reload()` after a write.
struct ScheduleWriter: Sendable {
    /// The current file of a schedule in its target layer.
    private struct CurrentFile {
        /// The URL of the `SCHEDULE.md`.
        let url: URL

        /// The full text of the file.
        let text: String

        /// The read of the file with the schedule rules.
        let read: ScheduleFileRead
    }

    /// The `enabled` key.
    private static let enabledKey = FrontmatterEnablement.key

    /// The `tags` key.
    private static let tagsKey = "tags"

    /// The local layers of the registry, lowest precedence first.
    let localLayers: [DotfolderStack.Layer]

    /// Makes a writer over local layers.
    ///
    /// - Parameter localLayers: The local layers, lowest precedence first.
    init(localLayers: [DotfolderStack.Layer]) {
        self.localLayers = localLayers
    }

    /// Writes a new schedule: `<root>/schedules/<id>/SCHEDULE.md`.
    ///
    /// The caller gives the id, as for `add agent`. A schedule of the same id
    /// in a different layer is not an error: the higher copy wins.
    ///
    /// - Parameters:
    ///   - id: The id of the new schedule: the name of its folder.
    ///   - fields: The fields of the new file. `schedule` and `prompt` are
    ///     required by the schedule rules.
    ///   - layer: The target layer.
    ///   - now: The current time.
    /// - Returns: The URL of the file that the add wrote.
    /// - Throws: `invalidID`, `layerUnavailable`, `alreadyExists`,
    ///   `refusedSchedule`, `untilNotLater`, `invalidFile`,
    ///   `coordinationFailed` or `writeFailed`.
    func add(
        id: String, fields: ScheduleFileFields, layer: AgentWriteLayer = .user, now: Date
    ) throws(ScheduleWriterError) -> [URL] {
        try Self.checkID(id)
        let target = try targetLayer(layer)
        guard copy(of: id, in: target) == nil else {
            throw .alreadyExists(id: id, layer: layer)
        }
        let zone = ScheduleFieldChanges.timeZone(of: [fields.timeZone])
        let changes = try ScheduleFieldChanges.changes(of: fields, timeZone: zone, now: now, current: nil)
        let text = try Self.emitted { () throws in try ScheduleFileText.make(changes, prompt: fields.prompt ?? "") }
        try Self.checkFindings(of: ScheduleFileRead(text: text, layer: layer), id: id, replacing: nil)
        let url = target.root.appending(path: ScheduleLayerScan.documentPath(of: id), directoryHint: .notDirectory)
        try Self.write(text, to: url)
        return [url]
    }

    /// Changes the given fields of a schedule, and removes the given keys.
    ///
    /// An edit with `enabled` true is refused when the new file shows an end
    /// (``ScheduleEnd``). An edit of `until`, `count` or `schedule` in the
    /// same call can give a new file with no end: an edit of `schedule` and
    /// of `until` checks the new value against `now`.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - fields: The new fields. A field that is `nil` does not change.
    ///   - keys: The keys to remove. `schedule` cannot go, and a key that
    ///     `fields` also gives cannot go.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    ///   - now: The current time.
    /// - Returns: The URL of the file, or an empty list when there is nothing
    ///   to change. The call then writes no file.
    /// - Throws: `invalidID`, `layerUnavailable`, `notFound`, `notLocal`,
    ///   `cannotRemove`, `refusedSchedule`, `untilNotLater`,
    ///   `unreadableFrontmatter`, `invalidFile`, `ended`,
    ///   `coordinationFailed` or `writeFailed`.
    func edit(
        id: String, fields: ScheduleFileFields, removing keys: Set<String> = [], layer: AgentWriteLayer? = nil,
        now: Date
    ) throws(ScheduleWriterError) -> [URL] {
        let endCheck = fields.enabled == true ? now : nil
        return try change(id, in: layer, checkingEndAt: endCheck) { current throws(ScheduleWriterError) in
            let zone = current.read.timeZone(given: fields.timeZone)
            let changes = try ScheduleFieldChanges.changes(of: fields, timeZone: zone, now: now, current: current.read)
            try ScheduleFieldChanges.checkRemovable(keys, besides: Set(changes.map(\.key)))
            return (changes + keys.sorted().map { ScheduleKeyChange(key: $0, value: nil) }, fields.prompt)
        }
    }

    /// Deletes the folder of a schedule in the target layer:
    /// `<root>/schedules/<id>/`. A copy in a different layer stays.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    /// - Returns: The URL of the folder that the remove deleted.
    /// - Throws: `invalidID`, `layerUnavailable`, `notFound`,
    ///   `coordinationFailed` or `writeFailed`.
    func remove(id: String, layer: AgentWriteLayer? = nil) throws(ScheduleWriterError) -> [URL] {
        let target = try located(id, in: layer)
        let folder = target.root.appending(
            path: ScheduleLayerScan.directoryName, directoryHint: .isDirectory
        ).appending(path: id, directoryHint: .isDirectory)
        do {
            try FileCoordination.delete(folder)
        } catch {
            throw ScheduleWriterError(error)
        }
        return [folder]
    }

    /// Turns a schedule on: `enabled: true`.
    ///
    /// A schedule that has ended (``ScheduleEnd``) is refused with a
    /// corrective, also when it is on: an edit of `until`, `count` or
    /// `schedule` makes it active again.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    ///   - now: The current time.
    /// - Returns: The URL of the file, or an empty list when the schedule is
    ///   on. The call then writes no file.
    /// - Throws: `ended`, or an error of
    ///   ``edit(id:fields:removing:layer:now:)``.
    func enable(id: String, layer: AgentWriteLayer? = nil, now: Date) throws(ScheduleWriterError) -> [URL] {
        try edit(id: id, fields: ScheduleFileFields(enabled: true), layer: layer, now: now)
    }

    /// Turns a schedule off: `enabled: false`.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    /// - Returns: The URL of the file, or an empty list when the schedule is
    ///   off. The call then writes no file.
    /// - Throws: `invalidID`, `layerUnavailable`, `notFound`, `notLocal`,
    ///   `unreadableFrontmatter`, `invalidFile`, `coordinationFailed` or
    ///   `writeFailed`.
    func disable(id: String, layer: AgentWriteLayer? = nil) throws(ScheduleWriterError) -> [URL] {
        try change(id, in: layer, checkingEndAt: nil) { current in
            guard current.read.frontmatter?.enablement != .disabled else {
                return ([], nil)
            }
            return ([ScheduleKeyChange(key: Self.enabledKey, value: ScheduleFieldChanges.flag(false))], nil)
        }
    }

    /// Adds tags to a schedule. Each tag that the file does not have goes
    /// after the tags of the file, in the given order.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - tags: The tags to add.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    /// - Returns: The URL of the file, or an empty list when the file has
    ///   each tag. The call then writes no file.
    /// - Throws: `blankTag`, or an error of ``disable(id:layer:)``.
    func tag(id: String, with tags: [String], layer: AgentWriteLayer? = nil) throws(ScheduleWriterError) -> [URL] {
        let given = try Self.checkedTags(tags)
        return try change(id, in: layer, checkingEndAt: nil) { current in
            let old = current.read.frontmatter?.tags ?? []
            let added = given.reduce(into: [String]()) { added, tag in
                if !old.contains(tag) && !added.contains(tag) {
                    added.append(tag)
                }
            }
            return (added.isEmpty ? [] : [Self.tagsChange(old + added)], nil)
        }
    }

    /// Removes tags from a schedule. With no tag left, the `tags` key goes.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - tags: The tags to remove.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    /// - Returns: The URL of the file, or an empty list when the file has
    ///   none of the tags. The call then writes no file.
    /// - Throws: `blankTag`, or an error of ``disable(id:layer:)``.
    func untag(id: String, removing tags: [String], layer: AgentWriteLayer? = nil) throws(ScheduleWriterError) -> [URL] {
        let given = try Self.checkedTags(tags)
        return try change(id, in: layer, checkingEndAt: nil) { current in
            let old = current.read.frontmatter?.tags ?? []
            let kept = old.filter { !given.contains($0) }
            return (kept == old ? [] : [Self.tagsChange(kept)], nil)
        }
    }

    /// Gives each write layer that holds a copy of a schedule, lowest
    /// precedence first.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The layers.
    func layers(holding id: String) -> [AgentWriteLayer] {
        localLayers.compactMap { layer in
            guard let writeLayer = AgentWriteLayer.allCases.first(where: { $0.source == layer.source }),
                (try? targetLayer(writeLayer))?.root == layer.root, copy(of: id, in: layer) != nil
            else {
                return nil
            }
            return writeLayer
        }
    }

    // MARK: - The steps of a change

    /// Reads the file of a schedule, makes the changes of `makeChanges`, and
    /// writes the new file when it differs.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    ///   - now: The current time of the end check, or `nil` for no end
    ///     check. The end check refuses a new file that shows an end.
    ///   - makeChanges: Gives the key changes and the new body, or `nil` to
    ///     keep the body, from the current file.
    /// - Returns: The URL of the file, or an empty list when there is nothing
    ///   to change.
    /// - Throws: ``ScheduleWriterError``.
    private func change(
        _ id: String, in layer: AgentWriteLayer?, checkingEndAt now: Date?,
        _ makeChanges: (CurrentFile) throws(ScheduleWriterError) -> ([ScheduleKeyChange], String?)
    ) throws(ScheduleWriterError) -> [URL] {
        let target = try located(id, in: layer)
        let current = try currentFile(of: id, in: target)
        let (changes, prompt) = try makeChanges(current)
        guard !changes.isEmpty || prompt != nil else {
            try Self.checkEnd(of: current.read, id: id, at: now)
            return []
        }
        let changed = try Self.emitted { () throws in try ScheduleFileText.changed(current.text, with: changes, prompt: prompt) }
        guard let text = changed else {
            throw .unreadableFrontmatter(id)
        }
        let read = ScheduleFileRead(text: text, layer: current.read.layer)
        try Self.checkFindings(of: read, id: id, replacing: current.read)
        try Self.checkEnd(of: read, id: id, at: now)
        guard text != current.text else {
            return []
        }
        try Self.write(text, to: current.url)
        return [current.url]
    }

    /// Gives the target layer of a change: the named layer, or the highest
    /// layer that holds the schedule.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The named layer, or `nil`.
    /// - Returns: The local layer that holds the schedule.
    /// - Throws: `invalidID`, `layerUnavailable` or `notFound`.
    private func located(_ id: String, in layer: AgentWriteLayer?) throws(ScheduleWriterError) -> DotfolderStack.Layer {
        try Self.checkID(id)
        let holders = layers(holding: id)
        guard let writeLayer = layer ?? holders.last else {
            throw .notFound(id: id, layer: nil, existsIn: [])
        }
        let target = try targetLayer(writeLayer)
        guard copy(of: id, in: target) != nil else {
            throw .notFound(id: id, layer: layer, existsIn: holders)
        }
        return target
    }

    /// Reads the file of a schedule in its target layer.
    ///
    /// The read goes through a `DotfolderStack` of the one target layer, the
    /// read of Extras, as the read of `AgentWriter`.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - target: The layer that holds it.
    /// - Returns: The file.
    /// - Throws: `notLocal` for a placeholder of a sync engine, or
    ///   `writeFailed` when the stack cannot read the file.
    private func currentFile(of id: String, in target: DotfolderStack.Layer) throws(ScheduleWriterError) -> CurrentFile {
        guard let copy = copy(of: id, in: target), copy.state == .document else {
            throw .notLocal(id)
        }
        guard let text = DotfolderStack(layers: [target]).content(copy.path) else {
            throw .writeFailed("The file \(copy.path) of the \(copy.layer.rawValue) layer cannot be read as text.")
        }
        return CurrentFile(
            url: target.root.appending(path: copy.path, directoryHint: .notDirectory), text: text,
            read: ScheduleFileRead(text: text, layer: copy.layer))
    }

    /// Gives the target layer of a write layer.
    ///
    /// - Parameter layer: The write layer.
    /// - Returns: The highest local layer with the source of `layer`.
    /// - Throws: `layerUnavailable` when no local layer has that source.
    private func targetLayer(_ layer: AgentWriteLayer) throws(ScheduleWriterError) -> DotfolderStack.Layer {
        guard let target = localLayers.last(where: { $0.source == layer.source }) else {
            throw .layerUnavailable(layer)
        }
        return target
    }

    /// Gives the copy of a schedule in one layer.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The local layer.
    /// - Returns: The copy, or `nil` when the layer does not hold the
    ///   schedule.
    private func copy(of id: String, in layer: DotfolderStack.Layer) -> ScheduleCopy? {
        // The writer scans one layer at a time, thus the position of the
        // layer in a build does not count: the scan of `AgentWriter` also
        // gives 0.
        ScheduleLayerScan(layer, at: 0).copies.first { $0.id == id }
    }

    // MARK: - The checks

    /// Refuses an id that the id rule refuses.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Throws: `invalidID`.
    private static func checkID(_ id: String) throws(ScheduleWriterError) {
        guard AgentDefinitionRules.isValidID(id) else {
            throw .invalidID(id)
        }
    }

    /// Refuses a new file with a finding of the schedule rules that the
    /// current file does not have. Thus a write does not break a valid
    /// schedule, and a finding that the file had before does not stop a
    /// different change. The off advisory is the result that a disable asks
    /// for, thus it is not refused.
    ///
    /// - Parameters:
    ///   - read: The read of the new file.
    ///   - id: The id of the schedule.
    ///   - current: The read of the current file, or `nil` for a new
    ///     schedule.
    /// - Throws: `invalidFile` with each new finding.
    private static func checkFindings(
        of read: ScheduleFileRead, id: String, replacing current: ScheduleFileRead?
    ) throws(ScheduleWriterError) {
        let old = current?.findings ?? []
        let added = read.findings.filter { $0.code != .disabledSchedule && !old.contains($0) }
        guard added.isEmpty else {
            throw .invalidFile(id: id, findings: added.map(\.message))
        }
    }

    /// Refuses a file that is on and shows an end at `now`.
    ///
    /// - Parameters:
    ///   - read: The read of the file.
    ///   - id: The id of the schedule.
    ///   - now: The current time, or `nil` for no check.
    /// - Throws: `ended`.
    private static func checkEnd(of read: ScheduleFileRead, id: String, at now: Date?) throws(ScheduleWriterError) {
        guard let now, let checked = read.checked,
            let end = ScheduleEnd.of(schedule: checked.schedule, until: checked.until, at: now)
        else {
            return
        }
        throw .ended(id: id, end: end, timeZone: checked.timeZone)
    }

    /// Trims each tag, and refuses a blank tag.
    ///
    /// - Parameter tags: The tags of a call.
    /// - Returns: The trimmed tags.
    /// - Throws: `blankTag`.
    private static func checkedTags(_ tags: [String]) throws(ScheduleWriterError) -> [String] {
        let trimmed = tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !trimmed.contains(where: \.isEmpty) else {
            throw .blankTag
        }
        return trimmed
    }

    /// The change of the `tags` key to `tags`. With no tag, the key goes.
    ///
    /// - Parameter tags: The new tags.
    /// - Returns: The change.
    private static func tagsChange(_ tags: [String]) -> ScheduleKeyChange {
        ScheduleKeyChange(key: tagsKey, value: tags.isEmpty ? nil : ScheduleFieldChanges.list(tags))
    }

    // MARK: - The file system

    /// Runs a text build of `ScheduleFileText`.
    ///
    /// - Parameter build: The build.
    /// - Returns: What the build gave.
    /// - Throws: `writeFailed` when the YAML emitter fails.
    private static func emitted<Value>(_ build: () throws -> Value) throws(ScheduleWriterError) -> Value {
        do {
            return try build()
        } catch {
            throw .writeFailed(String(describing: error))
        }
    }

    /// Writes `text` to the file at `url` in a coordinated write.
    ///
    /// - Parameters:
    ///   - text: The full text of the file.
    ///   - url: The file.
    /// - Throws: `coordinationFailed` or `writeFailed`.
    private static func write(_ text: String, to url: URL) throws(ScheduleWriterError) {
        do {
            try FileCoordination.write(text, to: url)
        } catch {
            throw ScheduleWriterError(error)
        }
    }
}
