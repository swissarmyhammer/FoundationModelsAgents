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
/// comments (`ScheduleFileText`). Each change of a schedule, with or without
/// a tag change, is ONE call of the shared write of Extras
/// (`CatalogTags.write`, `docs/SHARED-SURFACES.md` of
/// FoundationModelsExtras, section "Tags"): the key changes, the prompt and
/// the tags in one line edit of the `SCHEDULE.md`, and a removed tag also
/// from the entry of the schedule in the facts file `schedules.facts.yaml`
/// of the user layer. An added tag leaves that entry. Extras orders the two
/// writes and puts the facts entry back when the write of the file fails.
/// A write to a file with no frontmatter adds it: the fences and the keys go
/// before the text, and the text stays as the prompt, as in a write of an
/// agent. The schedule reader then reads each new
/// file: a write that gives the file a new finding of the schedule rules is
/// refused. The one exception is the off advisory that a disable asks for.
///
/// The writer has no clock: each check against the current time takes it as
/// a parameter. A one-time `schedule` must be later than it, an `until` must
/// be later than it, and a schedule that has ended (``ScheduleEnd``) cannot be
/// turned on.
///
/// An add and each delete are coordinated (`NSFileCoordinator`), thus a
/// sync engine sees the change. The shared write writes its files itself.
/// The writer does not reload: the caller calls `AgentRegistry.reload()`
/// after a write.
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

    /// The local layers of the registry, lowest precedence first.
    let localLayers: [DotfolderStack.Layer]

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
        let text = try Self.edited(id: id, text: "") { () throws(FrontmatterEditError) in
            try ScheduleFileText.make(changes, prompt: fields.prompt ?? "")
        }
        try Self.checkFindings(of: ScheduleFileRead(text: text, layer: layer), id: id, replacing: nil)
        let url = target.root.appending(path: ScheduleLayerScan.documentPath(of: id), directoryHint: .notDirectory)
        try FileCoordination.write(text, to: url, failingWith: ScheduleWriterError.self)
        return [url]
    }

    /// Changes the given fields of a schedule, and removes the given keys.
    /// An edit of a file with no frontmatter adds the fences and the keys.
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
    ///   - tags: The tag change, or `nil` for none. `fields.tags` replaces
    ///     the whole list, thus a call gives one of the two.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    ///   - now: The current time.
    /// - Returns: The `SCHEDULE.md` when it changed, then the facts file when
    ///   it changed. An empty list when there is nothing to change: the call
    ///   then writes no file.
    /// - Throws: `invalidID`, `layerUnavailable`, `notFound`, `notLocal`,
    ///   `cannotRemove`, `refusedSchedule`, `untilNotLater`,
    ///   `uneditableFrontmatter`, `invalidFile`, `ended`, `fileFailed` or
    ///   `writeFailed`.
    func edit(
        id: String, fields: ScheduleFileFields, removing keys: Set<String> = [], tags: TagEdit? = nil,
        layer: AgentWriteLayer? = nil, now: Date
    ) throws(ScheduleWriterError) -> [URL] {
        let endCheck = fields.enabled == true ? now : nil
        return try change(id, in: layer, tags: tags, checkingEndAt: endCheck) { current throws(ScheduleWriterError) in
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
        try FileCoordination.delete(folder, failingWith: ScheduleWriterError.self)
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
    ///   `uneditableFrontmatter`, `invalidFile`, `coordinationFailed` or
    ///   `writeFailed`.
    func disable(id: String, layer: AgentWriteLayer? = nil) throws(ScheduleWriterError) -> [URL] {
        try change(id, in: layer, tags: nil, checkingEndAt: nil) { current in
            guard current.read.frontmatter?.enablement != .disabled else {
                return ([], nil)
            }
            return ([ScheduleKeyChange(key: Self.enabledKey, value: .boolean(false))], nil)
        }
    }

    /// Adds tags to a schedule, with the one shared write. Each tag whose
    /// `TagKey` the file does not have goes after the tags of the file, in
    /// the given order, and the same tag leaves the facts entry of the
    /// schedule.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - tags: The tags to add.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    /// - Returns: The files that changed, or an empty list when the file has
    ///   each tag. The call then writes no file.
    /// - Throws: `invalidTags`, or an error of ``disable(id:layer:)``.
    func tag(id: String, with tags: [String], layer: AgentWriteLayer? = nil) throws(ScheduleWriterError) -> [URL] {
        let edit = try Self.tagEdit(add: tags, remove: [])
        return try change(id, in: layer, tags: edit, checkingEndAt: nil) { _ in ([], nil) }
    }

    /// Removes tags from a schedule, with the one shared write: from the
    /// `SCHEDULE.md` and from the facts entry, by `TagKey`. With no tag left,
    /// the `tags` key goes.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - tags: The tags to remove.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    /// - Returns: The files that changed, or an empty list when neither has
    ///   one of the tags. The call then writes no file.
    /// - Throws: `invalidTags`, or an error of ``disable(id:layer:)``.
    func untag(id: String, removing tags: [String], layer: AgentWriteLayer? = nil) throws(ScheduleWriterError) -> [URL] {
        let edit = try Self.tagEdit(add: [], remove: tags)
        return try change(id, in: layer, tags: edit, checkingEndAt: nil) { _ in ([], nil) }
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
    /// writes them with the tag change in ONE call of the shared write of
    /// Extras (`CatalogTags.write`). A call with no tag change goes through
    /// it too, with an empty `TagEdit` (rule w of the tags design). The check
    /// of the shared write reads the new text with the schedule rules and the
    /// end check, before any write.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` for the highest layer that holds
    ///     the schedule.
    ///   - tags: The tag change, or `nil` for none.
    ///   - now: The current time of the end check, or `nil` for no end
    ///     check. The end check refuses a new file that shows an end.
    ///   - makeChanges: Gives the key changes and the new body, or `nil` to
    ///     keep the body, from the current file.
    /// - Returns: The `SCHEDULE.md` when it changed, then the facts file when
    ///   it changed, or an empty list when there is nothing to change.
    /// - Throws: ``ScheduleWriterError``.
    private func change(
        _ id: String, in layer: AgentWriteLayer?, tags: TagEdit?, checkingEndAt now: Date?,
        _ makeChanges: (CurrentFile) throws(ScheduleWriterError) -> ([ScheduleKeyChange], String?)
    ) throws(ScheduleWriterError) -> [URL] {
        let target = try located(id, in: layer)
        let current = try currentFile(of: id, in: target)
        let (changes, prompt) = try makeChanges(current)
        let tagEdit = if let tags { tags } else { try Self.tagEdit(add: [], remove: []) }
        guard !changes.isEmpty || prompt != nil || !tagEdit.isEmpty else {
            try Self.checkEnd(of: current.read, id: id, at: now)
            return []
        }
        let facts = CatalogFactsLocation.scheduleFacts(in: localLayers)
        let factsBefore = facts?.facts(of: id)
        do {
            try CatalogTags.write(
                id: id, itemFile: current.url, changes: changes.map(\.change), body: prompt, tags: tagEdit,
                facts: facts
            ) { text in
                let read = ScheduleFileRead(text: text, layer: current.read.layer)
                try Self.checkFindings(of: read, id: id, replacing: current.read)
                try Self.checkEnd(of: read, id: id, at: now)
            }
        } catch {
            throw Self.writeError(error, id: id, text: current.text)
        }
        let changedFile = try currentFile(of: id, in: target).text != current.text ? [current.url] : []
        let changedFacts = facts.flatMap { $0.facts(of: id) != factsBefore ? [$0.fileURL] : nil } ?? []
        return changedFile + changedFacts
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

    /// Checks the tags of a call (`CatalogTags.edit(add:remove:)`).
    ///
    /// - Parameters:
    ///   - add: The tags to add.
    ///   - remove: The tags to remove.
    /// - Returns: The checked edit.
    /// - Throws: `invalidTags` for an empty tag or a tag in both lists.
    static func tagEdit(add: [String], remove: [String]) throws(ScheduleWriterError) -> TagEdit {
        do {
            return try CatalogTags.edit(add: add, remove: remove)
        } catch {
            throw .invalidTags(error)
        }
    }

    // MARK: - The line edit

    /// Runs a line edit of `ScheduleFileText`, and gives its refusal as the
    /// corrective of the writer.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - text: The full text of the file that the edit changes, or an
    ///     empty text for a new file.
    ///   - edit: The edit.
    /// - Returns: The new text.
    /// - Throws: `uneditableFrontmatter` with the reason of the refusal.
    private static func edited(
        id: String, text: String, _ edit: () throws(FrontmatterEditError) -> String
    ) throws(ScheduleWriterError) -> String {
        do {
            return try edit()
        } catch {
            throw .uneditableFrontmatter(id: id, reason: ScheduleFileText.refusal(of: error, in: text))
        }
    }

    /// Gives the error of the writer for an error of the shared write.
    ///
    /// - Parameters:
    ///   - error: The error of `CatalogTags.write`.
    ///   - id: The id of the schedule.
    ///   - text: The full text of the current file, for the reason of a
    ///     refused line edit.
    /// - Returns: The error of the check as it is, `uneditableFrontmatter`
    ///   for a refused line edit (`UNEDITABLE_FILE`), `fileFailed` for a
    ///   failed write (`FILE_FAILED`), or `writeFailed` for a failed read.
    private static func writeError(_ error: any Error, id: String, text: String) -> ScheduleWriterError {
        switch error {
        case let error as ScheduleWriterError:
            error
        case let error as FrontmatterEditError:
            .uneditableFrontmatter(id: id, reason: ScheduleFileText.refusal(of: error, in: text))
        case let error as TagWriteError:
            .fileFailed(error.message)
        default:
            .writeFailed(error.localizedDescription)
        }
    }
}
