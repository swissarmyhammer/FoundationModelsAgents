import Foundation
import FoundationModelsExtras
import FoundationModelsSkills

/// One entry of `list schedules`: a schedule that loaded, a schedule file
/// that did not load, or a schedule copy in the Trash.
///
/// The line of the entry is made with the entry, from the state of the
/// scheduler of this Mac at the time of the call. The metadata is the
/// metadata that the filter of the list and the search test.
struct ScheduleListEntry: TrashListEntry {
    /// The id of the entry in a list and in its cursor: the id of the
    /// schedule, or the id and the trash id of a copy in the Trash.
    let id: String

    /// The line of the entry in a list.
    let line: String

    /// The copy in the Trash, or `nil` for a schedule of a layer.
    let trashed: TrashedCopy?

    /// The title and the prompt, which the search ranks.
    let body: String

    /// The keys that a filter and a search test.
    let searchMetadata: SearchMetadata

    /// Gives the text that the search shows to the selection model: the id,
    /// then the title and the prompt.
    ///
    /// - Returns: The text of the entry.
    func renderBlock() -> String {
        [id, body].joined(separator: "\n")
    }

    /// Gives the body, which the search ranks: the title and the prompt of
    /// the entry. The text of ``renderBlock()`` is not read, because the
    /// entry holds its body.
    ///
    /// - Returns: The body, or `nil` for an entry with no text.
    func renderBody(from _: String) -> String? {
        AgentDefinitionRules.holdsText(body) ? body : nil
    }
}

/// How one schedule looks from this Mac: its state on this Mac and the Mac
/// that fires it, as a person reads them.
struct ScheduleItemView {
    /// The schedule.
    let definition: ScheduleDefinition

    /// The state of the scheduler of this Mac, or `nil` when this Mac does
    /// not fire the schedule, or did not read it yet.
    let state: ScheduleState?

    /// The Mac that fires the schedule, as a person reads it: the display
    /// name of this Mac, `on another Mac (<name>)` or `on another Mac`, or
    /// why no Mac fires it. The tool
    /// adds the one call that moves a schedule of another Mac here
    /// (``SchedulesToolText/machine(of:)``).
    let machine: String

    /// Whether another Mac fires the schedule.
    let isOnAnotherMac: Bool

    /// The Mac that the `machine` key names, from the list of the Macs, or
    /// `nil` for a schedule that names no Mac.
    let onMachine: ScheduleMachine?

    /// The name of the state, for example `ACTIVE`, or why this Mac shows no
    /// state.
    var stateName: String {
        guard let state else {
            return definition.machine == nil || isOnAnotherMac
                ? "not on this Mac" : "not read yet by the scheduler of this Mac"
        }
        return Self.name(of: state.state)
    }

    /// Gives the name of a state, as the endpoint gives it.
    ///
    /// - Parameter status: The state.
    /// - Returns: The name, for example `ACTIVE`.
    static func name(of status: ScheduleState.Status) -> String {
        SchedulesGraphState(status).rawValue
    }

    /// Makes the view of one schedule.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - state: The state of the scheduler of this Mac, or `nil`.
    ///   - machines: The list of the Macs of the user.
    ///   - context: The shared context of the tool: the id and the display
    ///     name of this Mac.
    init(
        _ definition: ScheduleDefinition, state: ScheduleState?, machines: ScheduleMachineList,
        in context: SchedulesToolContext
    ) {
        self.definition = definition
        self.state = state
        isOnAnotherMac = definition.machine.map { $0 != context.machine } ?? false
        onMachine = definition.machine.flatMap(machines.machine(id:))
        machine = Self.machineText(
            of: definition, state: state, isOnAnotherMac: isOnAnotherMac, onMachine: onMachine, in: context)
    }

    /// Gives the text of the Mac that fires a schedule.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - state: The state of the scheduler of this Mac, or `nil`.
    ///   - isOnAnotherMac: Whether another Mac fires the schedule.
    ///   - onMachine: The Mac that the `machine` key names, or `nil`. Its
    ///     name, from the list of the Macs, is in the text of another Mac.
    ///   - context: The shared context of the tool.
    /// - Returns: The text. It never holds the id of a Mac.
    private static func machineText(
        of definition: ScheduleDefinition, state: ScheduleState?, isOnAnotherMac: Bool, onMachine: ScheduleMachine?,
        in context: SchedulesToolContext
    ) -> String {
        if isOnAnotherMac {
            return ScheduleState.otherMachineReason(named: onMachine?.name)
        }
        guard definition.machine != nil else {
            return state?.machineReason ?? ScheduleState.unassignedReason
        }
        return SchedulesToolText.onThisMac(named: context.machineName)
    }
}

extension SchedulesToolContext {
    /// Gives the view of each schedule of the catalog, with the state of the
    /// scheduler of this Mac.
    ///
    /// - Parameter catalog: The catalog.
    /// - Returns: The views, by id.
    func views(of catalog: ScheduleCatalog) async -> [String: ScheduleItemView] {
        let states = Dictionary(uniqueKeysWithValues: await runner.states().map { ($0.id, $0) })
        let machines = machineList(of: catalog)
        return Dictionary(
            uniqueKeysWithValues: catalog.definitions.map { definition in
                (
                    definition.id,
                    ScheduleItemView(definition, state: states[definition.id], machines: machines, in: self)
                )
            })
    }

    /// Gives the entry of each schedule that loaded, in id order.
    ///
    /// - Parameter catalog: The catalog.
    /// - Returns: The entries.
    func liveEntries(of catalog: ScheduleCatalog) async -> [ScheduleListEntry] {
        let views = await views(of: catalog)
        let agents = registry.catalog()
        return catalog.definitions.compactMap { definition in
            views[definition.id].map { view in
                ScheduleListEntry(
                    view, tags: catalog.tags(of: definition.id),
                    agentName: agents.definition(named: definition.agent)?.displayName)
            }
        }
    }

    /// Gives the entries of `list schedules`: each schedule that loaded, each
    /// schedule file that did not load, and each schedule copy in the Trash.
    ///
    /// - Parameter catalog: The catalog.
    /// - Returns: The entries, in no order.
    /// - Throws: ``ScheduleWriterError`` when a Trash folder cannot be read.
    func listEntries(of catalog: ScheduleCatalog) async throws(ScheduleWriterError) -> [ScheduleListEntry] {
        try await itemEntries(of: catalog) + ScheduleLoadFailure.all(in: catalog).map(ScheduleListEntry.init)
    }

    /// Gives the entries of the items of the list of the `schedules`
    /// endpoint: each schedule that loaded, and each schedule copy in the
    /// Trash. A schedule file that did not load is no item: `diagnostics`
    /// names it with its reason.
    ///
    /// - Parameter catalog: The catalog.
    /// - Returns: The entries, in no order.
    /// - Throws: ``ScheduleWriterError`` when a Trash folder cannot be read.
    func itemEntries(of catalog: ScheduleCatalog) async throws(ScheduleWriterError) -> [ScheduleListEntry] {
        let trashed = try writer.trashedCopies(in: nil).map { copy in
            ScheduleListEntry(trashed: copy, frontmatter: Self.frontmatter(of: copy))
        }
        return await liveEntries(of: catalog) + trashed
    }

    /// Reads the frontmatter of the `SCHEDULE.md` of a schedule copy in the
    /// Trash, with the read of a schedule file.
    ///
    /// - Parameter copy: The copy in the Trash.
    /// - Returns: The frontmatter, or `nil` when the file has none or it does
    ///   not decode.
    static func frontmatter(of copy: TrashedCopy) -> ScheduleFrontmatter? {
        let layer = DotfolderStack.Layer(source: copy.layer.source, root: copy.url)
        return FrontmatterDocumentStack(base: DotfolderStack(layers: [layer]), decode: ScheduleFrontmatter.decode)
            .item(at: ScheduleLayerScan.documentName)?.value.metadata
    }
}

/// A schedule file that did not load: the first skip of its id.
struct ScheduleLoadFailure {
    /// The id of the schedule: the name of its folder.
    let id: String

    /// The first skip of the file.
    let skip: ScheduleDiagnostic

    /// Gives each schedule file of the catalog that did not load, in the
    /// order of the diagnostics.
    ///
    /// - Parameter catalog: The catalog.
    /// - Returns: One failure for each id that has a skip.
    static func all(in catalog: ScheduleCatalog) -> [ScheduleLoadFailure] {
        let failures = catalog.diagnostics.filter { $0.severity == .skip }.map { skip in
            ScheduleLoadFailure(
                id: skip.schedule ?? skip.provenance.url.deletingLastPathComponent().lastPathComponent, skip: skip)
        }
        let ids = failures.map(\.id)
        return failures.enumerated().filter { index, failure in
            ids.firstIndex(of: failure.id) == index && catalog.definition(named: failure.id) == nil
        }.map(\.element)
    }

    /// Gives the failure of one id.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - catalog: The catalog.
    /// - Returns: The failure, or `nil` when the id has no file that did not
    ///   load.
    static func of(_ id: String, in catalog: ScheduleCatalog) -> ScheduleLoadFailure? {
        all(in: catalog).first { $0.id == id }
    }
}

extension ScheduleListEntry {
    /// The key of the layer of a schedule.
    private static let layerKey = "layer"

    /// The key of the state of a schedule on this Mac.
    private static let stateKey = "state"

    /// The noun of the reference to the agent of a schedule.
    private static let agentNoun = "agent"

    /// Makes the entry of a schedule that loaded.
    ///
    /// - Parameters:
    ///   - view: The schedule and its state on this Mac.
    ///   - tags: The effective tags of the schedule.
    ///   - agentName: The display name of the agent of the schedule, or
    ///     `nil` when the catalog has no such agent. The reference to the
    ///     agent gives `agent.id`, `agent.name`, and `agent`, which matches
    ///     the name or the id (`SearchMetadata.noun(_:id:name:)`).
    init(_ view: ScheduleItemView, tags: [String], agentName: String?) {
        let definition = view.definition
        id = definition.id
        line = SchedulesToolText.line(of: view)
        trashed = nil
        body = [definition.title, definition.prompt].compactMap(\.self).joined(separator: "\n")
        var values: [String: MetadataValue] = [
            SearchMetadata.Key.name: .text(definition.displayTitle),
            Self.layerKey: .text(CatalogLayer.Name(definition.layer.source).rawValue),
            FrontmatterEnablement.key: .bool(definition.isEnabled),
            Self.stateKey: .text(view.stateName),
            Trash.metadataKey: .bool(false)
        ]
        values.merge(SearchMetadata.noun(Self.agentNoun, id: definition.agent, name: agentName)) { own, _ in own }
        if !tags.isEmpty {
            values[SearchMetadata.Key.tags] = .list(tags.map(MetadataValue.text))
        }
        searchMetadata = SearchMetadata(values)
    }

    /// Makes the entry of a schedule file that did not load.
    ///
    /// - Parameter failure: The file and its first skip.
    init(_ failure: ScheduleLoadFailure) {
        id = failure.id
        line = SchedulesToolText.line(of: failure)
        trashed = nil
        body = ""
        searchMetadata = SearchMetadata([
            SearchMetadata.Key.name: .text(failure.id), Trash.metadataKey: .bool(false)
        ])
    }

    /// Makes the entry of a schedule copy in the Trash. Its metadata has the
    /// key `trashed` (`Trash.metadataKey`) true and the time of the trash as
    /// `updated`. Its title and its tags are those of its file in the Trash.
    ///
    /// - Parameters:
    ///   - copy: The copy in the Trash.
    ///   - frontmatter: The frontmatter of its file in the Trash, or `nil`.
    init(trashed copy: TrashedCopy, frontmatter: ScheduleFrontmatter?) {
        id = "\(copy.id) \(copy.trashID)"
        line = SchedulesToolText.line(of: copy, title: frontmatter?.title)
        trashed = copy
        body = frontmatter?.title ?? ""
        var values: [String: MetadataValue] = [
            SearchMetadata.Key.name: .text(frontmatter?.title ?? copy.id),
            Self.layerKey: .text(CatalogLayer.Name(copy.layer.source).rawValue),
            Trash.metadataKey: .bool(true),
            SearchMetadata.Key.updated: .date(copy.trashedAt)
        ]
        if let tags = frontmatter?.tags, !tags.isEmpty {
            values[SearchMetadata.Key.tags] = .list(tags.map(MetadataValue.text))
        }
        searchMetadata = SearchMetadata(values)
    }
}

extension CatalogDiagnostic {
    /// Makes the shared `Diagnostic` object of a diagnostic of the schedules.
    ///
    /// - Parameter diagnostic: The diagnostic.
    init(_ diagnostic: ScheduleDiagnostic) {
        self.init(
            code: diagnostic.code.rawValue, severity: Severity(diagnostic.severity),
            id: diagnostic.schedule.map(ToolkitID.init(_:)), path: diagnostic.provenance.url.path,
            message: diagnostic.message)
    }
}
