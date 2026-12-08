import FoundationModelsExtras

/// The change log of the `schedules` endpoint, and the one step that appends
/// to it (EXTRAS-9 rule 9).
///
/// A step (``sync()``) reads each schedule of the catalog with its state on
/// this Mac, compares it with what the last step read, and appends one change
/// with the ids that differ: a schedule that is new in `added`, a schedule
/// whose `Schedule` object or diagnostics differ in `changed`, and a schedule
/// that is gone in `removed`. Thus each change of a file, of a facts entry and
/// of the state of the scheduler gives an id, and an id never comes two times
/// for one change.
///
/// The endpoint runs a step for each change of ``ScheduleRunner/changes``
/// and each catalog of ``AgentRegistry/onReload``, at the start of each call,
/// and at the end of each mutation. Thus a mutation returns after its change
/// is in the log, and the cursor of a call is the cursor of each change that
/// the call can read. The first step reads the schedules and appends nothing:
/// no client has a cursor before it.
actor SchedulesGraphFeed {
    /// The change log of the schedules.
    nonisolated let changeLog = ChangeLog<ChangedIDs>(capacity: AgentRegistry.CurrentBuild.changeLogCapacity)

    /// The context of the reads: the scheduler and the display name of this
    /// Mac.
    nonisolated let context: SchedulesToolContext

    /// What the last step read for each id, or `nil` before the first step.
    private var published: [String: Content]?

    /// Makes the feed. It reads nothing until the first step.
    ///
    /// - Parameter context: The context of the reads.
    init(context: SchedulesToolContext) {
        self.context = context
    }

    /// Reads the schedules, and appends one change when an id differs from
    /// the last step. The first step reads and appends nothing.
    func sync() async {
        let current = await contents()
        guard let published else {
            published = current
            return
        }
        self.published = current
        let added = current.keys.filter { published[$0] == nil }
        let removed = published.keys.filter { current[$0] == nil }
        let changed = current.filter { id, content in published[id].map { $0 != content } ?? false }.keys
        guard !(added.isEmpty && changed.isEmpty && removed.isEmpty) else {
            return
        }
        await changeLog.append(ChangedIDs(added: added.sorted(), changed: changed.sorted(), removed: removed.sorted()))
    }

    /// Reads the content of each id: each schedule that loaded, and each id
    /// that a diagnostic names.
    ///
    /// - Returns: The content of each id.
    private func contents() async -> [String: Content] {
        let catalog = context.catalog
        let views = await context.views(of: catalog)
        let ids = Set(views.keys).union(catalog.diagnostics.compactMap(\.schedule))
        return Dictionary(
            uniqueKeysWithValues: ids.map { id in
                let diagnostics = catalog.diagnostics.filter { $0.schedule == id }.map(CatalogDiagnostic.init(_:))
                return (id, Content(schedule: views[id].map { SchedulesGraphSchedule($0, in: catalog) }, diagnostics: diagnostics))
            })
    }

    /// What one step reads for one id.
    private struct Content: Equatable {
        /// The `Schedule` object, or `nil` for an id with no schedule that
        /// loaded.
        let schedule: SchedulesGraphSchedule?

        /// Each diagnostic that names the id.
        let diagnostics: [CatalogDiagnostic]
    }
}
