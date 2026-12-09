import Foundation
import FoundationModelsExtras

// The types of the `schedules` GraphQL endpoint: the state enum, the
// `Schedule` object, and the arguments of the queries. Each object is a value
// made from one catalog of the registry and the state of the scheduler of
// this Mac at the time of the call.

/// The state of a schedule on this Mac, as the `schedules` tool and the
/// `schedules` endpoint name it.
enum SchedulesGraphState: String, Codable, CaseIterable, Sendable {
    /// The schedule fires on its schedule.
    case active = "ACTIVE"

    /// The `enabled` key of the file is `false`: the schedule does not fire
    /// until it is enabled.
    case paused = "PAUSED"

    /// The schedule does not fire again.
    case ended = "ENDED"

    /// The schedule names no Mac, thus no Mac fires it.
    case unassigned = "UNASSIGNED"

    /// The schedule names another Mac, thus this Mac does not fire it.
    case otherMachine = "OTHER_MACHINE"

    /// Gives the name of a state of the scheduler.
    ///
    /// - Parameter status: The state of the scheduler.
    init(_ status: ScheduleState.Status) {
        switch status {
        case .active: self = .active
        case .paused: self = .paused
        case .ended: self = .ended
        case .unassigned: self = .unassigned
        case .otherMachine: self = .otherMachine
        }
    }
}

/// The `Schedule` object: one schedule of the catalog with its state on this
/// Mac, or one schedule copy in the Trash.
///
/// Each field has the name of the key of the `SCHEDULE.md`, or of the field
/// of the state that `show schedule` gives. No field gives the id of a Mac:
/// `machine` is the text that a person reads.
struct SchedulesGraphSchedule: Equatable, Sendable {
    /// The id of the schedule: the name of its folder.
    let id: ToolkitID

    /// The `title` key, or `nil`.
    let title: String?

    /// The `schedule` key in its normal form, or `nil` for a copy in the
    /// Trash.
    var schedule: String?

    /// The `scheduleText` key, or `nil`.
    var scheduleText: String?

    /// The IANA time zone of the schedule, or `nil` for a copy in the Trash.
    var timeZone: String?

    /// The id of the agent of each firing, or `nil` for a copy in the Trash.
    var agent: ToolkitID?

    /// The prompt of each firing, or `nil` for a copy in the Trash.
    var prompt: String?

    /// The `until` key, or `nil`.
    var until: DateTime?

    /// The `count` key, or `nil`.
    var count: Int?

    /// `false` when the `enabled` key is `false`.
    let enabled: Bool

    /// The tags. For a live schedule, its effective tags: the tags of its
    /// file, then the tags of its facts entry. For a copy in the Trash, the
    /// tags of its file in the Trash.
    let tags: [String]

    /// The `folder` key as an absolute path, or `nil`.
    var folder: String?

    /// The Mac that fires the schedule, as a person reads it, or `nil` for a
    /// copy in the Trash.
    var machine: String?

    /// The Mac that the `machine` key names, for a picker, or `nil` for a
    /// schedule that names no Mac and for a copy in the Trash.
    var onMachine: SchedulesGraphMachine?

    /// The `notify` key: the session that gets each result as mail, or
    /// `nil`.
    var notify: ToolkitID?

    /// The layer of the file.
    let layer: CatalogLayer

    /// The state on this Mac, or `nil` when this Mac shows no state: a
    /// schedule that the scheduler did not read yet, and a copy in the Trash.
    var state: SchedulesGraphState?

    /// Why the schedule ended, or `nil`.
    var endReason: String?

    /// The time of the next firing, or `nil`.
    var nextFiring: DateTime?

    /// The time of the last firing, or `nil`.
    var lastFiring: DateTime?

    /// The result of the last firing, or `nil`.
    var lastResult: String?

    /// The run of a firing that works now, or `nil`.
    var liveRunId: ToolkitID?

    /// The count of the firings that started a run, or `nil` with no state.
    var runCount: Int?

    /// The count of the skipped firings, or `nil` with no state.
    var skippedCount: Int?

    /// The count of the missed firings, or `nil` with no state.
    var missedCount: Int?

    /// Each diagnostic of the catalog that names the schedule.
    var diagnostics: [CatalogDiagnostic] = []

    /// The trash id of a copy in the Trash, or `nil` for a live schedule.
    var trashID: ToolkitID?

    /// The time of the trash of a copy in the Trash, in ISO 8601 and UTC, or
    /// `nil` for a live schedule.
    var trashedAt: String?

    /// The box of ``uncovered``.
    private var uncoveredBox: AgentsGraphBox<SchedulesGraphSchedule>?

    /// The live schedule of the same id that the trash of this copy uncovered
    /// in a lower layer, or `nil` for a live schedule and when no such
    /// schedule applies.
    var uncovered: SchedulesGraphSchedule? {
        uncoveredBox?.item
    }

    /// Makes the object of one schedule of a catalog.
    ///
    /// - Parameters:
    ///   - view: The schedule and its state on this Mac.
    ///   - catalog: The catalog that holds the schedule. It gives the tags
    ///     and the diagnostics.
    init(_ view: ScheduleItemView, in catalog: ScheduleCatalog) {
        let definition = view.definition
        id = ToolkitID(definition.id)
        title = definition.title
        schedule = definition.schedule.normalized(timeZone: definition.timeZone)
        scheduleText = definition.scheduleText
        timeZone = definition.timeZone.identifier
        agent = ToolkitID(definition.agent)
        prompt = definition.prompt
        until = definition.until.map(DateTime.init)
        count = definition.count
        enabled = definition.isEnabled
        tags = catalog.tags(of: definition.id)
        folder = definition.folder?.path
        machine = view.machine
        onMachine = view.onMachine.map(SchedulesGraphMachine.init)
        notify = definition.notify.map { ToolkitID($0.description) }
        layer = CatalogLayer(name: CatalogLayer.Name(definition.layer.source), root: definition.provenance.layerRoot.path)
        diagnostics = catalog.diagnostics.filter { $0.schedule == definition.id }.map(CatalogDiagnostic.init(_:))
        guard let state = view.state else {
            return
        }
        self.state = SchedulesGraphState(state.state)
        endReason = state.endReason
        nextFiring = state.nextFiring.map(DateTime.init)
        lastFiring = state.lastFiring.map(DateTime.init)
        lastResult = state.lastResult
        liveRunId = state.liveRunID.map { ToolkitID($0.description) }
        runCount = state.runCount
        skippedCount = state.skippedCount
        missedCount = state.missedCount
    }

    /// Makes the object of a schedule copy in the Trash, from its file in the
    /// Trash: the fields of the line of `list schedules`, and the Trash.
    ///
    /// - Parameters:
    ///   - copy: The copy in the Trash.
    ///   - uncovered: The live schedule of the same id that the trash
    ///     uncovered in a lower layer, or `nil`.
    init(trashed copy: TrashedCopy, uncovered: SchedulesGraphSchedule?) {
        let frontmatter = SchedulesToolContext.frontmatter(of: copy)
        id = ToolkitID(copy.id)
        title = frontmatter?.title
        enabled = frontmatter?.enablement.isEnabled ?? true
        tags = frontmatter?.tags ?? []
        layer = CatalogLayer(name: CatalogLayer.Name(copy.layer.source), root: copy.layerRoot.path)
        trashID = ToolkitID(copy.trashID)
        trashedAt = copy.trashedAt.formatted(.iso8601)
        uncoveredBox = uncovered.map(AgentsGraphBox.init)
    }
}

/// The `Machine` object: one Mac of the user (``ScheduleMachine``).
struct SchedulesGraphMachine: Equatable, Sendable {
    /// The opaque id of the Mac: the value of `machine` that moves a
    /// schedule to it.
    let id: ToolkitID

    /// The display name of the Mac, or `nil` when no source names it.
    let name: String?

    /// Whether the Mac is this Mac.
    let isThisMac: Bool

    /// The modification time of the machines file of the Mac, or `nil`.
    let lastSeen: DateTime?

    /// Makes the object of one Mac.
    ///
    /// - Parameter machine: The Mac.
    init(_ machine: ScheduleMachine) {
        id = ToolkitID(machine.id)
        name = machine.name
        isThisMac = machine.isThisMac
        lastSeen = machine.lastSeen.map(DateTime.init)
    }
}

// MARK: - Arguments

/// The arguments of `Query.schedules`: the page and the filter.
struct SchedulesGraphListArguments: Codable, Sendable {
    /// The most schedules of the page, or `nil` for `ListPaging.defaultSize`.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The query that each schedule of the page must pass, or `nil`.
    let filter: String?
}

/// The arguments of `Query.schedule`.
struct SchedulesGraphScheduleArguments: Codable, Sendable {
    /// The id of the schedule.
    let id: ToolkitID
}
