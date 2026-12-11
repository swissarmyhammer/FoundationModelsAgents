import Foundation
import FoundationModelsExtras
import GraphQL

/// The `schedules` GraphQL endpoint: the schedules of the user layer and the
/// open project layers, with the state of each on this Mac, over the one
/// ``ScheduleRunner`` of the process.
///
/// The endpoint conforms to the `schedules` tool (``SchedulesTool``, contract
/// rule 5): each verb of the tool is also a field here, with the same
/// parameters and result, and the endpoint runs the same work
/// through the same shared context (``SchedulesToolContext``).
///
/// - `Query.schedules(first:after:filter:)` gives one page of the schedules,
///   the page of `list schedules`. `filter: "is:trashed"` gives the Trash.
/// - `Query.schedule(id:)` gives the schedule of `show schedule`, or `null`.
/// - `Query.searchSchedules(query:first:after:)` gives one page of
///   `search schedules`.
/// - `Query.diagnostics(first:after:)` gives one page of the findings of
///   `list diagnostics`: also of a file that did not load, which is no item.
/// - `Query.machines` gives the Macs of the user (``ScheduleMachineList``):
///   this Mac, the machines files of the user layer, and the Macs of the
///   schedule files. The endpoint only has it: the tool has no operation for
///   it. `Schedule.onMachine` gives the Mac of one schedule.
/// - `Query.cursor` and `Subscription.changes(after:)` give the changes of
///   the schedules: one `ScheduleChange` for each change of a file, of the
///   tags, of the diagnostics, or of the state on this Mac
///   (``SchedulesGraphFeed``), from ``ScheduleRunner/changes`` and each
///   reload of the registry.
/// - A document is strict: the endpoint rewrites no name. A wrong field,
///   argument or `input` field fails validation with
///   `GRAPHQL_VALIDATION_FAILED`, and `extensions.correction` names the
///   nearest real names and the real name of a name hint (``nameHints``).
///
/// The endpoint has the scope of the server: the scheduler is one for each
/// process, over each open layer. A host makes one endpoint for its one
/// scheduler and keeps it, thus each client reads one change log.
public final class SchedulesGraph: GraphQLEndpoint {
    /// The name of the endpoint.
    public static let endpointName = "schedules"

    /// The name hints of the endpoint, for the correction of a wrong name
    /// (`GraphQLNameCorrection` of Extras). A hint gives the real name of a
    /// wrong name that is too far by spelling for the nearest search. It only
    /// adds text to `extensions.correction`: the wrong name still fails.
    ///
    /// The hints are the names that the endpoint rewrote before: the verbs
    /// `get`, `list`, `find`, `create`, `edit`, `remove`, `delete` and `run`,
    /// `scheduleCursor` for `cursor`, `name`, `schedule` and `task` for the `id` of a
    /// schedule, and `since` for `after`.
    static let nameHints: [String: String] = [
        "Query.getSchedule": "schedule",
        "Query.listSchedules": "schedules",
        "Query.findSchedules": "searchSchedules",
        "Query.scheduleCursor": "cursor",
        "Query.schedule.name": NounAliasTable.idParameter,
        "Query.schedule.schedule": NounAliasTable.idParameter,
        "Query.schedule.task": NounAliasTable.idParameter,
        "Diagnostic.schedule": NounAliasTable.idParameter,
        "Subscription.changes.since": "after",
        "Mutation.createSchedule": "addSchedule",
        "Mutation.editSchedule": "updateSchedule",
        "Mutation.removeSchedule": "trashSchedule",
        "Mutation.deleteSchedule": "trashSchedule",
        "Mutation.runSchedule": "startSchedule"
    ]

    /// The operations of the `schedules` tool that have no root field of
    /// their own: `updateSchedule` does their work, with `enabled` for
    /// `enable schedule` and `disable schedule`, and with `addTags` and
    /// `removeTags` for `tag schedule` and `untag schedule` (the column of
    /// the tags of the catalog contract).
    static let operationsInUpdate = [
        SchedulesEnable.opString, SchedulesDisable.opString, SchedulesTag.opString, SchedulesUntag.opString
    ]

    /// The names that only the endpoint has: `addTags` and `removeTags` of
    /// `updateSchedule`, whose work `tag schedule` and `untag schedule` do in
    /// the tool. The check of the field marks reads them.
    static let endpointOnlyNames: Set<GraphQLCatalogOneSidedName> = Set(
        ["addTags", "removeTags"].map { name in
            GraphQLCatalogOneSidedName(
                name, onlyIn: .endpoint, reason: "tag schedule and untag schedule do its work in the tool.")
        })

    /// The name of the endpoint.
    public let name = endpointName

    /// The version of the schema, for the live endpoint and the schema-only
    /// group.
    static let schemaVersion = "1"

    /// The version of the schema.
    public let version = schemaVersion

    /// The scope of the endpoint: the server, because the scheduler is one
    /// for each process.
    static let endpointScope = GraphQLEndpointScope.server

    /// The scope of the endpoint: the server, because the scheduler is one
    /// for each process.
    public let scope = endpointScope

    /// The marks of the root fields: the operations of the `schedules` tool
    /// that do the work of each one (Extras
    /// `GraphQLCatalogGroup.derivedFieldMarks(tool:operations:)`), thus each
    /// mark has the facts that its operations declare. The init derives them
    /// one time (``derivedFieldMarks(sdl:tool:)``).
    ///
    /// `updateSchedule` has `edit`, `enable`, `disable`, `tag` and
    /// `untag schedule`, each with the fact `change`. `startSchedule` has
    /// `start schedule` (`delegate`), and `emptyTrash` has `empty trash`
    /// (`delete`). `machines` has `list diagnostics`, a read
    /// (``fieldOperations``): the tool has no operation of its own for it. The
    /// feed `changes` and the `cursor` read and run no operation, and have a
    /// mark with no operation.
    public let fieldMarks: GraphQLFieldMarks

    /// The schema of the gate of each direct call, built one time at init
    /// from the SDL of the endpoint (Extras `GraphQLGateSchema`).
    let gateSchema: GraphQLGateSchema

    /// The feed of the change log. A test reads it to see its release.
    let feed: SchedulesGraphFeed

    /// The Graphiti engine of the endpoint.
    private let api: SchedulesGraphAPI

    /// The task that makes a step of the feed for each change of the
    /// scheduler and each reload of the registry. It holds the scheduler and
    /// the feed weakly, and holds one only while it works for a change. Thus
    /// a release of the endpoint releases them, and does not wait for the end
    /// of the task. The `deinit` cancels it.
    private let follow: Task<Void, Never>

    /// Makes the endpoint over the one scheduler of the process.
    ///
    /// - Parameters:
    ///   - runner: The one scheduler of the process. It gives the registry of
    ///     the schedules, the id of this Mac, the clock, and the state of each
    ///     schedule. A mutation writes the files of its registry.
    ///   - machineName: The display name of this Mac, for example its
    ///     computer name. The `machine` field shows it in place of the id.
    /// - Throws: An error of the schema builder.
    public init(runner: ScheduleRunner, machineName: String) throws {
        let feed = SchedulesGraphFeed(
            context: SchedulesToolContext(runner: runner, machineName: machineName, sessionFolder: nil))
        self.feed = feed
        api = try SchedulesGraphAPI(feed: feed)
        fieldMarks = Self.derivedFieldMarks(sdl: api.sdl)
        gateSchema = GraphQLGateSchema(schema: api.executableSchema)
        let changes = runner.changes
        let reloads = runner.registry.onReload
        follow = Task { [weak runner, weak feed] in
            await withDiscardingTaskGroup { group in
                group.addTask { [weak feed] in
                    for await _ in changes {
                        await feed?.sync()
                    }
                }
                group.addTask { [weak runner, weak feed] in
                    // A pass of the scheduler over the new catalog comes first, thus the step reads the state of
                    // a new schedule, and a write does not give its id two times: once with no state, then again.
                    for await _ in reloads {
                        await runner?.tick()
                        await feed?.sync()
                    }
                }
            }
        }
    }

    /// Stops the follow of the changes.
    deinit {
        follow.cancel()
    }

    /// The schema of the endpoint in SDL.
    public var schema: String {
        api.sdl
    }

    /// The schema that runs the documents of the endpoint. The gate checks a
    /// call against it, thus a check gets each default that the resolver gets.
    public var executableSchema: GraphQLSchema? {
        api.executableSchema
    }

    /// The name hints of the endpoint: the corrections of a wrong name that
    /// the endpoint gives, the same hints that `respond` and
    /// the gate get.
    public var nameHints: [String: String] {
        Self.nameHints
    }

    /// Runs one GraphQL document.
    ///
    /// The gate of Extras runs first, with `refusesUnknownCaller`: a mutation
    /// of a call with no viewer and no `ToolContext` gets `UNKNOWN_CALLER`,
    /// and its resolver does no work. A host that calls this endpoint
    /// directly, outside the composed endpoint, thus gets the same refusal.
    ///
    /// - Parameters:
    ///   - query: The GraphQL document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent.
    /// - Returns: The GraphQL response as JSON text.
    /// - Throws: A fault that is not a GraphQL error.
    public func execute(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async throws -> String {
        if let denial = try await CatalogFieldMarks.gateDenial(
            query: query, variables: variables, operationName: operationName, endpoint: self, schema: gateSchema,
            viewer: viewer, nameHints: Self.nameHints)
        {
            return denial
        }
        let context = await SchedulesGraphContext(feed: feed)
        return try await api.respond(
            to: query, variables: variables, operationName: operationName, nameHints: Self.nameHints,
            formattedWith: .sortedKeys, context: context)
    }

    /// The number of responses that a subscription stored in its stream when
    /// ``subscribe(query:variables:operationName:viewer:)`` returned: the
    /// count of the changes after its cursor (``AgentsGraphStoredResponses``).
    /// With no cursor, and with the cursor of the newest change, it is 0. A
    /// cursor that the log cannot resume after gives 1: the response with
    /// `RESYNC_REQUIRED`. The call makes a step of the feed first, as a
    /// subscription does.
    ///
    /// - Parameters:
    ///   - query: The subscription document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document, or `nil`.
    /// - Returns: The count, or `nil` for a document that does not parse or
    ///   is not the subscription.
    public func storedResponseCount(
        ofSubscription query: String, variables: [String: Map], operationName: String?
    ) async -> Int? {
        await feed.sync()
        let subscription = AgentsGraphStoredResponses(
            query: query, variables: variables, operationName: operationName,
            changeLogs: [SchedulesGraphAPI.changesFieldName: feed.changeLog])
        return await subscription?.count()
    }

    /// Starts one GraphQL subscription.
    ///
    /// `changes(after:)` gives one response for each change after the cursor.
    /// A cursor that the change log cannot resume after gives one final
    /// response with `RESYNC_REQUIRED`, and the stream then ends.
    ///
    /// - Parameters:
    ///   - query: The subscription document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent.
    /// - Returns: The GraphQL response of each event as JSON text.
    /// - Throws: A fault that is not a GraphQL error.
    public func subscribe(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async throws -> AsyncThrowingStream<String, Error> {
        let context = await SchedulesGraphContext(feed: feed)
        return try await api.subscribe(
            to: query, variables: variables, operationName: operationName, nameHints: Self.nameHints,
            formattedWith: .sortedKeys, context: context)
    }
}

/// A call that the `schedules` GraphQL endpoint refuses, and that no writer
/// gives: the endpoint gives the ``ScheduleWriterError``, the
/// ``ScheduleInputRefusal`` and the ``ScheduleStartRefusal`` of the shared
/// context itself.
///
/// The endpoint gives each case in the `errors` list of a response, with its
/// ``code`` in `extensions.code`, its ``message`` for a person, and its
/// ``correction`` for a model in `extensions.correction`. An id that no
/// schedule has is not an error: `schedule(id:)` gives `null`.
enum SchedulesGraphError: CodedError, Equatable {
    /// `CATALOG_NOT_LOADED`: the host did not load the registry yet, thus the
    /// registry read no file.
    case catalogNotLoaded

    /// `INVALID_SCHEDULE`: a write put the file of the schedule in place, but
    /// it does not load.
    case notLoaded(id: String)

    /// The code of ``catalogNotLoaded``.
    static let catalogNotLoadedCode = "CATALOG_NOT_LOADED"

    /// Each code that the endpoint gives of its own, for the code check of
    /// the conventions (EXTRAS-9 rule 8): the codes of this type, then the
    /// codes of the search. The codes of the toolkit, for example
    /// `NOT_FOUND`, are not in the list.
    static var codes: [String] {
        [catalogNotLoadedCode] + SchedulesAliases.schedule.errorCodes.all
            + [CatalogTags.Code.uneditableFile, CatalogTags.Code.invalidTags, CatalogTags.Code.fileFailed]
            + AgentSearchRefusal.codes
    }

    /// The code of the error.
    var code: String {
        switch self {
        case .catalogNotLoaded: Self.catalogNotLoadedCode
        case .notLoaded: SchedulesAliases.schedule.errorCodes.invalid
        }
    }

    /// The text for a person, in Apple's style.
    var message: String {
        switch self {
        case .catalogNotLoaded: "Schedules aren’t loaded yet."
        case .notLoaded(let id): "The schedule “\(id)” was saved, but it couldn’t be loaded."
        }
    }

    /// The text for a model: what is wrong, and how to correct the call.
    var correction: String? {
        switch self {
        case .catalogNotLoaded:
            "The schedules are not loaded yet. Send the query again after the host loads the registry."
        case .notLoaded(let id):
            "The file of the schedule \"\(id)\" is written, but it does not load. Read diagnostics in the group "
                + "`\(GroupCorrection.schedules)` to see why."
        }
    }
}
