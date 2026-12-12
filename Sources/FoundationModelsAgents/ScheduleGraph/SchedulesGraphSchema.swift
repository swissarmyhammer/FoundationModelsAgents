import Foundation
import FoundationModelsExtras
import FoundationModelsSkills
import Graphiti
import GraphQL

// The GraphQL schema of the `schedules` endpoint: the context, the resolver of
// the queries, and the Graphiti API over the one scheduler of the process. The
// types are in `SchedulesGraphTypes.swift`, and the mutations in
// `SchedulesGraphMutations.swift`.

// MARK: - Resolver and context

/// The context of one call of the `schedules` endpoint: the cursor of the
/// change log when the call started, and the shared context of
/// the `schedules` tool, which each field reads.
///
/// The call makes a step of the feed (``SchedulesGraphFeed/sync()``) before
/// it reads the cursor, thus each change of the schedules up to the cursor is
/// in the state that the call reads. A client uses the order of the catalog
/// contract: `cursor`, then `schedules`, then `changes(after:)` with that
/// cursor. A change can come that the state already has, thus the client
/// reads the schedule of each change again.
struct SchedulesGraphContext: GraphQLRunContext {
    /// The warnings of the call.
    let warnings = ResponseWarnings()

    /// The cursor of the newest change when the call started.
    let cursor: String

    /// The shared context of the `schedules` tool: the scheduler, the
    /// registry and the display name of this Mac.
    let tool: SchedulesToolContext

    /// Makes a step of the feed, then reads its cursor.
    ///
    /// - Parameter feed: The feed of the endpoint.
    init(feed: SchedulesGraphFeed) async {
        await feed.sync()
        cursor = await feed.changeLog.cursor
        tool = feed.context
    }

    /// Gives the catalog of the schedules.
    ///
    /// - Returns: The catalog. The call does no I/O.
    /// - Throws: ``SchedulesGraphError/catalogNotLoaded`` before the first
    ///   load of the registry: its empty catalog does not tell that the layers
    ///   hold no schedule.
    func loadedCatalog() throws -> ScheduleCatalog {
        guard tool.registry.isLoaded else {
            throw SchedulesGraphError.catalogNotLoaded
        }
        return tool.catalog
    }
}

/// The root resolver of the `schedules` endpoint over its feed.
///
/// Each field reads the catalog of the registry of the one scheduler of the
/// process and the state of that scheduler, through the shared context of the
/// `schedules` tool (``SchedulesToolContext``). Thus a query and an operation
/// of the tool give the same schedules, in the same pages.
struct SchedulesGraphResolver: Sendable {
    /// The feed of the change log of the endpoint.
    let feed: SchedulesGraphFeed

    /// Resolves `Query.cursor`.
    ///
    /// - Parameter context: The context of the call.
    /// - Returns: The cursor of the newest change when the call started.
    func cursor(context: SchedulesGraphContext, arguments _: NoArguments) -> String {
        context.cursor
    }

    /// Resolves the source stream of `Subscription.changes`.
    ///
    /// - Parameter arguments: The cursor to resume after.
    /// - Returns: The changes after the cursor, or only the changes after the
    ///   start of the subscription when there is no cursor. The stream ends
    ///   with `RESYNC_REQUIRED` when the log cannot resume after the cursor.
    func changes(
        context _: SchedulesGraphContext, arguments: AgentsGraphChangesArguments
    ) async -> ChangeLog<ChangedIDs>.Changes {
        await feed.changeLog.changes(after: arguments.after)
    }

    /// Resolves `Query.schedules`: one page of the schedules, the page of
    /// `list schedules` of the tool (``AgentsPaging/trashListPage(of:filter:request:list:)``).
    /// A schedule file that did not load is no item: `diagnostics` names it.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The size and the cursor of the page, and the filter.
    /// - Returns: The page, sorted by id. A filter with `is:trashed` gives the
    ///   schedule copies in the Trash, newest first.
    /// - Throws: ``SchedulesGraphError/catalogNotLoaded`` before the first
    ///   load. `INVALID_QUERY` for a filter that does not parse. `PageError`
    ///   for a `first` below one or an `after` that is not a cursor of the
    ///   list. `INTERNAL` when a Trash folder cannot be read.
    func schedules(
        context: SchedulesGraphContext, arguments: SchedulesGraphListArguments
    ) async throws -> AgentsGraphPage<SchedulesGraphSchedule> {
        let catalog = try context.loadedCatalog()
        let request = try PageRequest(size: arguments.first, cursor: arguments.after)
        let tool = context.tool
        if arguments.filter.map(AgentDefinitionRules.holdsText) ?? false {
            try await tool.registry.currentBuild.progress.wait()
        }
        let entries: [ScheduleListEntry]
        do {
            entries = try await tool.itemEntries(of: catalog)
        } catch {
            throw GraphQLToolkitError.internalFailure(detail: error.message)
        }
        let page = try AgentsPaging.trashListPage(
            of: entries, filter: arguments.filter, request: request, list: AgentsPaging.schedulesList)
        let views = await tool.views(of: catalog)
        return AgentsGraphPage(page) { entry in
            Self.schedule(of: entry, views: views, in: catalog)
        }
    }

    /// Resolves `Query.schedule`: the schedule that `show schedule` shows.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The id of the schedule.
    /// - Returns: The schedule, or `nil` when no schedule that loaded has the
    ///   id.
    /// - Throws: ``SchedulesGraphError/catalogNotLoaded`` before the first
    ///   load.
    func schedule(
        context: SchedulesGraphContext, arguments: SchedulesGraphScheduleArguments
    ) async throws -> SchedulesGraphSchedule? {
        let catalog = try context.loadedCatalog()
        return await context.tool.view(of: arguments.id.text).map { view in SchedulesGraphSchedule(view, in: catalog) }
    }

    /// Resolves `Query.searchSchedules`: the search of `search schedules`
    /// in the standard page form
    /// (``SchedulesToolContext/searchPage(query:filter:first:after:)``).
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The query and the page.
    /// - Returns: The page, best first.
    /// - Throws: ``SchedulesGraphError/catalogNotLoaded`` before the first
    ///   load. `INVALID_QUERY` for a blank query, a query that does not parse
    ///   or a query that names the Trash, `INVALID_CURSOR` for a wrong cursor,
    ///   and `INVALID_PAGE_SIZE` for a `first` below one.
    func searchSchedules(
        context: SchedulesGraphContext, arguments: AgentsGraphSearchArguments
    ) async throws -> AgentsGraphSearchPage<SchedulesGraphSchedule> {
        let catalog = try context.loadedCatalog()
        let tool = context.tool
        let page = try await tool.searchPage(
            query: arguments.query, filter: arguments.filter, first: arguments.first, after: arguments.after)
        let views = await tool.views(of: catalog)
        return AgentsGraphSearchPage(page, noun: SchedulesAliases.schedule.singular) { hit in
            views[hit.id].map { SchedulesGraphSchedule($0, in: catalog) }
        }
    }

    /// Resolves `Query.machines`: the list of the Macs of the user
    /// (``ScheduleMachineList``). Each source that did not read gives a
    /// warning, and the list comes from the other sources.
    ///
    /// - Parameter context: The context of the call.
    /// - Returns: The Macs: this Mac first.
    /// - Throws: ``SchedulesGraphError/catalogNotLoaded`` before the first
    ///   load: the schedule files give Macs too.
    func machines(context: SchedulesGraphContext, arguments _: NoArguments) async throws -> [SchedulesGraphMachine] {
        let list = context.tool.machineList(of: try context.loadedCatalog())
        for problem in list.problems {
            await context.warnings.add(problem)
        }
        return list.machines.map(SchedulesGraphMachine.init)
    }

    /// Resolves `Query.diagnostics`: the findings of `list diagnostics`.
    ///
    /// - Parameter context: The context of the call.
    /// - Returns: Each diagnostic of the catalog, in the order of the catalog:
    ///   also each diagnostic of a file that did not load.
    /// - Throws: ``SchedulesGraphError/catalogNotLoaded`` before the first
    ///   load.
    func diagnostics(context: SchedulesGraphContext, arguments _: NoArguments) throws -> [CatalogDiagnostic] {
        try context.loadedCatalog().diagnostics.map(CatalogDiagnostic.init(_:))
    }

    /// The object of an entry of a page of `Query.schedules`: a schedule of
    /// the catalog, or a copy in the Trash with the schedule that it
    /// uncovered.
    ///
    /// - Parameters:
    ///   - entry: The entry.
    ///   - views: The view of each schedule of the catalog, by id.
    ///   - catalog: The catalog of the call.
    /// - Returns: The object, or `nil` for an entry of a file that did not
    ///   load, which is no item.
    static func schedule(
        of entry: ScheduleListEntry, views: [String: ScheduleItemView], in catalog: ScheduleCatalog
    ) -> SchedulesGraphSchedule? {
        guard let copy = entry.trashed else {
            return views[entry.id].map { view in SchedulesGraphSchedule(view, in: catalog) }
        }
        return SchedulesGraphSchedule(trashed: copy, uncovered: uncovered(by: copy, views: views, in: catalog))
    }

    /// Gives the live schedule of the id of a copy in the Trash that is in a
    /// lower layer than the copy: the schedule that the trash uncovered.
    ///
    /// - Parameters:
    ///   - copy: The copy in the Trash.
    ///   - views: The view of each schedule of the catalog, by id.
    ///   - catalog: The catalog.
    /// - Returns: The schedule, or `nil` when no such schedule applies.
    static func uncovered(
        by copy: TrashedCopy, views: [String: ScheduleItemView], in catalog: ScheduleCatalog
    ) -> SchedulesGraphSchedule? {
        let order = AgentWriteLayer.allCases
        guard let view = views[copy.id], let live = order.firstIndex(of: view.definition.layer),
            let trashed = order.firstIndex(of: copy.layer), live < trashed
        else {
            return nil
        }
        return SchedulesGraphSchedule(view, in: catalog)
    }
}

// MARK: - The API

/// The Graphiti engine of the `schedules` endpoint.
struct SchedulesGraphAPI: API {
    /// The type of a component of the schema.
    typealias SchemaType = TypeComponent<SchedulesGraphResolver, SchedulesGraphContext>

    /// The type of a root field of the schema.
    typealias QueryField = FieldComponent<SchedulesGraphResolver, SchedulesGraphContext>

    /// The name of the subscription of the changes of the schedules.
    static let changesFieldName = "changes"

    /// The root resolver.
    let resolver: SchedulesGraphResolver

    /// The schema.
    let schema: Schema<SchedulesGraphResolver, SchedulesGraphContext>

    /// Builds the schema over the feed of the endpoint.
    ///
    /// `addDiagnostics(at:)` of the toolkit gives the shared `Diagnostic`
    /// type, its `DiagnosticSeverity` enum, and the `Query.diagnostics` page.
    /// `addLayer(of:names:)` gives `ScheduleLayer` and `ScheduleLayerName`.
    ///
    /// - Parameter feed: The feed of the change log of the endpoint.
    /// - Throws: An error of the schema builder.
    init(feed: SchedulesGraphFeed) throws {
        resolver = SchedulesGraphResolver(feed: feed)
        schema = try Self.makeSchema()
    }

    /// Builds the schema of the endpoint. It needs no scheduler and no
    /// store: the live endpoint and the schema-only group
    /// (``SchedulesGraph/schemaOnlyGroup()``) both use it, thus they give the
    /// same SDL.
    ///
    /// - Returns: The schema.
    /// - Throws: An error of the schema builder.
    static func makeSchema() throws -> Schema<SchedulesGraphResolver, SchedulesGraphContext> {
        try sharedSchema.get()
    }

    /// The schema, built once per process. A built schema is never freed, so each
    /// instance of the endpoint shares this one; the per-call values travel in the context.
    private static let sharedSchema = Result { try buildSchema() }

    /// Builds the schema. Only ``sharedSchema`` calls it.
    private static func buildSchema() throws -> Schema<SchedulesGraphResolver, SchedulesGraphContext> {
        try SchemaBuilder(SchedulesGraphResolver.self, SchedulesGraphContext.self)
            .addToolkitScalars()
            .addToolkitIDScalar()
            .addUnifiedSearchTypes()
            .addLayer(of: SchedulesAliases.schedule, names: [.user, .project])
            .addDiagnostics(at: SchedulesGraphResolver.diagnostics)
            .add {
                Self.stateEnum()
                Self.machineType()
                Self.scheduleType()
                AgentsGraphPage<SchedulesGraphSchedule>.type(itemType: Self.itemType)
                AgentsGraphSearchPage<SchedulesGraphSchedule>.type(
                    as: "ScheduleSearchPage", noun: SchedulesAliases.schedule)
                Self.changeType()
                Self.emptyTrashPayloadType()
                Self.addInput()
                Self.updateInput()
                Self.trashInput()
                Self.restoreInput()
                Self.emptyTrashInput()
                Self.startInput()
            }
            .addQuery {
                Self.cursorField()
                Self.schedulesField()
                Self.scheduleField()
                Self.searchSchedulesField()
                Self.machinesField()
            }
            .addMutation {
                Self.addScheduleField()
                Self.updateScheduleField()
                Self.trashScheduleField()
                Self.restoreScheduleField()
                Self.emptyTrashField()
                Self.startScheduleField()
            }
            .addSubscription {
                Self.changesField()
            }
            .build()
    }

    /// The GraphQL name of the item type.
    static let itemType = "Schedule"

    // MARK: Types

    /// The `ScheduleState` enum.
    ///
    /// - Returns: The enum.
    private static func stateEnum() -> SchemaType {
        Enum(SchedulesGraphState.self, as: "ScheduleState") {
            Value(.active).description("The schedule fires on its schedule.")
            Value(.paused).description("The enabled key is false: the schedule does not fire until it is enabled.")
            Value(.ended).description("The schedule does not fire again: its until, its count or its one time is past.")
            Value(.unassigned).description("The schedule names no Mac, thus no Mac fires it.")
            Value(.otherMachine)
                .description(
                    "The schedule names another Mac, thus this Mac does not fire it. A run that worked when the "
                        + "schedule moved goes on to its end on the old Mac.")
        }
        .description("The state of a schedule on this Mac.")
    }

    /// The `Machine` type.
    ///
    /// - Returns: The type.
    private static func machineType() -> SchemaType {
        Type(SchedulesGraphMachine.self, as: "Machine") {
            Field("id", at: \.id)
                .description(
                    "The opaque id of the Mac. Give it as machine of updateSchedule to move a schedule to that Mac.")
            Field("name", at: \.name)
                .description(
                    "The display name of the Mac: the name of its machines file, else the machineName of the newest "
                        + "schedule file that names it. Null when no source names it.")
            Field("isThisMac", at: \.isThisMac).description("True for this Mac.")
            Field("lastSeen", at: \.lastSeen)
                .description(
                    "The time of the machines file of the Mac: its last start that the sync gave. Null for a Mac that "
                        + "has no machines file.")
        }
        .description(
            "One Mac of the user: this Mac, a Mac with a machines file in the user layer, or a Mac that a schedule "
                + "file names.")
    }

    /// The `Schedule` type.
    ///
    /// - Returns: The type.
    private static func scheduleType() -> SchemaType {
        Type(SchedulesGraphSchedule.self, as: itemType) {
            Field("id", at: \.id).description("The id of the schedule: the name of its folder.")
            Field("title", at: \.title).description("The title key: a short name to show, or null.")
            Field("schedule", at: \.schedule)
                .description(
                    "When the schedule fires, in its normal form: a cron expression, one date and time, or an "
                        + "interval. Null for a copy in the Trash.")
            Field("scheduleText", at: \.scheduleText)
                .description("The words of the person that the schedule comes from, or null.")
            Field("timeZone", at: \.timeZone)
                .description("The IANA time zone of the schedule. Null for a copy in the Trash.")
            Field("agent", at: \.agent).description("The id of the agent of each firing. Null for a copy in the Trash.")
            Field("prompt", at: \.prompt).description("The full task of each firing. Null for a copy in the Trash.")
            Field("until", at: \.until).description("The time after which the schedule does not fire, or null.")
            Field("count", at: \.count).description("The most firings of the schedule on its Mac, or null.")
            Field("enabled", at: \.enabled).description("False when the enabled key is false: the schedule is paused.")
            Field("tags", at: \.tags)
                .description(
                    "The tags of the schedule: the tags key of its SCHEDULE.md, then the tags of its entry in the "
                        + "facts file of the user layer, each tag once. For a copy in the Trash, the tags of its file.")
            Field("folder", at: \.folder)
                .description("The folder that each firing of a schedule of the user layer starts in, or null.")
            Field("machine", at: \.machine)
                .description(
                    "The Mac that fires the schedule, as a person reads it: the name of this Mac, on another Mac "
                        + "with the name of that Mac when it is known, "
                        + "or why no Mac fires it. Never the id of a Mac. Null for a copy in the Trash.")
            Field("onMachine", at: \.onMachine)
                .description(
                    "The Mac that the machine key names, for a picker. Null for a schedule that names no Mac, and for "
                        + "a copy in the Trash.")
            Field("notify", at: \.notify)
                .description("The session that also gets the result of each firing as mail, or null.")
            Field("layer", at: \.layer).description("The layer of the SCHEDULE.md.")
            Field("state", at: \.state)
                .description(
                    "The state on this Mac. Null when this Mac shows no state: a schedule that the scheduler did "
                        + "not read yet, and a copy in the Trash.")
            Field("endReason", at: \.endReason).description("Why the schedule ended, or null.")
            Field("nextFiring", at: \.nextFiring)
                .description("The time of the next firing on this Mac, or null when it does not fire.")
            Field("lastFiring", at: \.lastFiring).description("The time of the last firing on this Mac, or null.")
            Field("lastResult", at: \.lastResult)
                .description("The result of the last firing on this Mac, or why it could not start a run, or null.")
            Field("liveRunId", at: \.liveRunId)
                .description("The run of a firing that works now, or null.")
            Field("runCount", at: \.runCount)
                .description("The count of the firings on this Mac that started a run. Null with no state.")
            Field("skippedCount", at: \.skippedCount)
                .description(
                    "The count of the firings that were skipped, because the run before still worked. Null with "
                        + "no state.")
            Field("missedCount", at: \.missedCount)
                .description(
                    "The count of the firings that were missed while the process was down. Null with no state.")
            Field("diagnostics", at: \.diagnostics)
                .description("Each finding of the load of the catalog that names this schedule.")
            Field("trashID", at: \.trashID)
                .description("The trash id of a copy in the Trash, for restoreSchedule. Null for a live schedule.")
            Field("trashedAt", at: \.trashedAt)
                .description(
                    "The time of the trash of a copy in the Trash, in ISO 8601 and UTC. Null for a live schedule.")
            Field("uncovered", at: \.uncovered)
                .description(
                    "For a copy in the Trash: the live schedule of the same id that the trash uncovered in a "
                        + "lower layer. Null when no such schedule applies, and for a live schedule.")
        }
        .description(
            "One schedule: an agent, a prompt and a schedule in a SCHEDULE.md of the user or the project layer, "
                + "with its state on this Mac. Only one Mac fires it.")
    }

    /// The `ScheduleChange` type: the shared change shape of the toolkit,
    /// ``IDChange``.
    ///
    /// - Returns: The type.
    private static func changeType() -> SchemaType {
        Type(IDChange.self, as: "ScheduleChange") {
            Field("cursor", at: \.cursor).description("The cursor that resumes after this change.")
            Field("at", at: \.at).description("The time of the change.")
            Field("added", at: \.added)
                .description("The ids of the new or restored schedules. Query schedule(id:) for each.")
            Field("changed", at: \.changed)
                .description(
                    "The ids of the schedules whose file, tags, diagnostics or state on this Mac changed, for "
                        + "example by a firing or its result. Query schedule(id:) for each.")
            Field("removed", at: \.removed)
                .description("The ids of the schedules that went to the Trash or are gone. They need no query.")
        }
        .description("One change of the schedules.")
    }

    // MARK: Query fields

    /// The `Query.cursor` field.
    ///
    /// - Returns: The field.
    private static func cursorField() -> QueryField {
        Field("cursor", at: SchedulesGraphResolver.cursor).description(GraphQLChangeFeedText.cursor)
    }

    /// The `Query.schedules` field.
    ///
    /// - Returns: The field.
    private static func schedulesField() -> QueryField {
        Field("schedules", at: SchedulesGraphResolver.schedules) {
            Argument(GraphQLPage.firstArgument, at: \.first).defaultValue(ListPaging.defaultSize)
                .description(ListPaging.firstText)
            Argument(GraphQLPage.afterArgument, at: \.after).description(ListPaging.afterText)
            Argument("filter", at: \.filter).description(AgentsToolGuides.filter)
        }
        .description(
            "One page of the schedules of the user layer and the project layers, sorted by id, with the state "
                + "of each on this Mac. A file that did not load is in diagnostics. filter: \"is:trashed\" gives "
                + "the Trash. Gives INVALID_QUERY for a filter that does not parse.")
    }

    /// The `Query.schedule(id:)` field.
    ///
    /// - Returns: The field.
    private static func scheduleField() -> QueryField {
        Field("schedule", at: SchedulesGraphResolver.schedule) {
            Argument("id", at: \.id).description("The id of the schedule.")
        }
        .description("One schedule with its state on this Mac, or null when no schedule that loaded has the id.")
    }

    /// The `Query.searchSchedules` field.
    ///
    /// - Returns: The field.
    private static func searchSchedulesField() -> QueryField {
        Field("searchSchedules", at: SchedulesGraphResolver.searchSchedules) {
            Argument("query", at: \.query).description(SearchQuery.syntaxSummary)
            Argument(GraphQLPage.firstArgument, at: \.first).defaultValue(ListPaging.defaultSize)
                .description(ListPaging.firstText)
            Argument("after", at: \.after)
                .description("The nextCursor of the page before, with the same query. Omit it for the first page.")
            Argument("filter", at: \.filter).description(AgentsGraphResolver.searchFilterText)
        }
        .description(
            "Searches the schedules that loaded, the best match first. The Trash is not in the search. Gives "
                + "INVALID_QUERY, INVALID_CURSOR or INVALID_PAGE_SIZE for a wrong argument.")
    }

    /// The `Query.machines` field.
    ///
    /// - Returns: The field.
    private static func machinesField() -> QueryField {
        Field("machines", at: SchedulesGraphResolver.machines)
            .description(
                "The Macs of the user, this Mac first: this Mac, each Mac with a machines file in the user layer, "
                    + "and each Mac that a schedule file names. Give the id of one as machine of updateSchedule to "
                    + "move a schedule to that Mac. A machines file that does not read gives a warning.")
    }

    // MARK: Subscription fields

    /// The `Subscription.changes(after:)` field: one ``IDChange`` for each
    /// entry of the change log.
    ///
    /// - Returns: The field.
    private static func changesField() -> QueryField {
        SubscriptionField(
            changesFieldName,
            at: { (entry: ChangeLogEntry<ChangedIDs>) in
                { (_: SchedulesGraphContext, _: AgentsGraphChangesArguments) async throws -> IDChange in
                    IDChange(entry)
                }
            },
            atSub: SchedulesGraphResolver.changes
        ) {
            Argument(AgentsGraphAPI.cursorArgumentName, at: \.after)
                .description("The cursor to resume after, from cursor or a change. Omit it for the new changes only.")
        }
        .description(
            "One change for each change of the schedules: a file, its tags, its diagnostics, or its state on "
                + "this Mac. A change can come that you already have: query the schedule again. A cursor that "
                + "cannot resume gives RESYNC_REQUIRED.")
    }
}
