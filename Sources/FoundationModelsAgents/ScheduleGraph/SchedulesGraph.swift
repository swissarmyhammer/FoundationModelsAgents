import Foundation
import FoundationModelsExtras
import GraphQL
import Operations

/// The `schedules` GraphQL endpoint: the schedules of the user layer and the
/// open project layers, with the state of each on this Mac, over the one
/// ``ScheduleRunner`` of the process.
///
/// The endpoint conforms to the `schedules` tool (``SchedulesTool``, contract
/// rule 5): each verb of the tool is also a field here, with the same
/// parameters, aliases and result, and the endpoint runs the same work
/// through the same shared context (``SchedulesToolContext``).
///
/// - `Query.schedules(first:after:filter:)` gives one page of the schedules,
///   the page of `list schedules`. `filter: "is:trashed"` gives the Trash.
/// - `Query.schedule(id:)` gives the schedule of `show schedule`, or `null`.
/// - `Query.searchSchedules(query:first:after:)` gives one page of
///   `search schedules`. `findSchedules` is its alias.
/// - `Query.diagnostics(first:after:)` gives one page of the findings of
///   `list diagnostics`: also of a file that did not load, which is no item.
/// - `Query.cursor` and `Subscription.changes(after:)` give the changes of
///   the schedules: one `ScheduleChange` for each change of a file, of the
///   tags, of the diagnostics, or of the state on this Mac
///   (``SchedulesGraphFeed``), from ``ScheduleRunner/changes`` and each
///   reload of the registry. `scheduleCursor` names `cursor`, and
///   `scheduleChanges` and `schedulesChanges` name `changes`.
///
/// The endpoint has the scope of the server: the scheduler is one for each
/// process, over each open layer. A host makes one endpoint for its one
/// scheduler and keeps it, thus each client reads one change log.
public final class SchedulesGraph: GraphQLEndpoint {
    /// The name of the endpoint.
    public static let endpointName = "schedules"

    /// The other names that a call can write for the names of the schema: the
    /// alias table that the `schedules` tool reads too
    /// (``SchedulesAliases/schedule``). The `id` of a `Diagnostic` takes
    /// `schedule`.
    static let rules = GraphQLNameRules(
        aliases: GraphQLAliasTable(byType: ["Diagnostic": ["id": [SchedulesAliases.schedule.singular]]]),
        nouns: [SchedulesAliases.schedule]
    )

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

    /// The version of the schema.
    public let version = "1"

    /// The scope of the endpoint: the server, because the scheduler is one
    /// for each process.
    public let scope = GraphQLEndpointScope.server

    /// The name rules of the endpoint (``rules``), so that the gate of a call
    /// sees the canonical names.
    public var nameRules: GraphQLNameRules {
        Self.rules
    }

    /// The marks of the root fields: the operation of the `schedules` tool
    /// that each one runs, and which one an external viewer can select (each
    /// query and the subscription, and no mutation).
    public let fieldMarks: GraphQLFieldMarks

    /// The feed of the change log.
    private let feed: SchedulesGraphFeed

    /// The Graphiti engine of the endpoint.
    private let api: SchedulesGraphAPI

    /// The task that makes a step of the feed for each change of the
    /// scheduler and each reload of the registry. The `deinit` cancels it.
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
        let tool = try SchedulesTool.make(runner: runner, machineName: machineName, sessionFolder: nil)
        fieldMarks = Self.fieldMarks(descriptors: tool.operationTool.operationDescriptors)
        let registry = runner.registry
        follow = Task {
            await withDiscardingTaskGroup { group in
                group.addTask {
                    for await _ in runner.changes {
                        await feed.sync()
                    }
                }
                group.addTask {
                    // A pass of the scheduler over the new catalog comes first, thus the step reads the state of
                    // a new schedule, and a write does not give its id two times: once with no state, then again.
                    for await _ in registry.onReload {
                        await runner.tick()
                        await feed.sync()
                    }
                }
            }
        }
    }

    /// The names of the page parameters: `limit` and `cursor` in the tool,
    /// `first` and `after` in the endpoint.
    private static let pageRenames = ["limit": GraphQLPage.firstArgument, "cursor": GraphQLPage.afterArgument]

    /// The root field of each operation of the tool, by the op of the
    /// operation, and the parameters whose name in the endpoint is another
    /// name.
    private static let operationFields: [(coordinate: String, op: String, renamed: [String: String])] = [
        ("Query.schedules", SchedulesList.opString, pageRenames),
        ("Query.schedule", SchedulesShow.opString, [:]),
        ("Query.searchSchedules", SchedulesSearch.opString, pageRenames),
        ("Query.diagnostics", SchedulesListDiagnostics.opString, pageRenames),
        ("Mutation.addSchedule", SchedulesAdd.opString, [:]),
        ("Mutation.updateSchedule", SchedulesEdit.opString, [:]),
        ("Mutation.trashSchedule", SchedulesTrash.opString, [:]),
        ("Mutation.restoreSchedule", SchedulesRestore.opString, [:]),
        ("Mutation.emptyTrash", SchedulesEmptyTrash.opString, [:]),
        ("Mutation.startSchedule", SchedulesStart.opString, [:])
    ]

    /// The root fields that run no operation of the tool. An external viewer
    /// can select them: they only read.
    private static let readFieldsWithNoOperation = ["Query.cursor", "Subscription.changes"]

    /// Makes the marks of the root fields from the operations of the tool,
    /// thus each mark has the facts of its operation: `startSchedule` has
    /// `.delegate`, and `emptyTrash` has `.delete`. An external viewer can
    /// select a query and the subscription, and no mutation.
    ///
    /// - Parameter descriptors: The operations of the `schedules` tool.
    /// - Returns: The marks.
    private static func fieldMarks(descriptors: [OperationDescriptor]) -> GraphQLFieldMarks {
        let operationMarks = operationFields.compactMap { field -> (String, GraphQLFieldMark)? in
            descriptors.first { $0.opString == field.op }.map { descriptor in
                (
                    field.coordinate,
                    GraphQLFieldMark(
                        externalViewer: field.coordinate.hasPrefix("Query."),
                        operation: GraphQLFieldOperation(
                            tool: SchedulesTool.toolName, descriptor: descriptor, renamedParameters: field.renamed))
                )
            }
        }
        let readMarks = readFieldsWithNoOperation.map { coordinate in
            (coordinate, GraphQLFieldMark(externalViewer: true))
        }
        return GraphQLFieldMarks(Dictionary(uniqueKeysWithValues: operationMarks + readMarks))
    }

    /// Stops the follow of the changes.
    deinit {
        follow.cancel()
    }

    /// The schema of the endpoint in SDL.
    public var schema: String {
        api.sdl
    }

    /// Runs one GraphQL document.
    ///
    /// - Parameters:
    ///   - query: The GraphQL document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document to run, or `nil`.
    ///   - viewer: The client that makes the call, or `nil` for the agent. A
    ///     mutation refuses an `external` client.
    /// - Returns: The GraphQL response as JSON text.
    /// - Throws: A fault that is not a GraphQL error.
    public func execute(
        query: String, variables: [String: Map], operationName: String?, viewer: GraphQLViewer?
    ) async throws -> String {
        let context = await SchedulesGraphContext(feed: feed, viewer: viewer)
        return try await api.respond(
            to: query, variables: variables, operationName: operationName, rules: Self.rules,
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
            query: query, variables: variables, operationName: operationName, schema: api.schema.schema,
            rules: Self.rules, changeLogs: [SchedulesGraphAPI.changesFieldName: feed.changeLog])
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
        let context = await SchedulesGraphContext(feed: feed, viewer: viewer)
        return try await api.subscribe(
            to: query, variables: variables, operationName: operationName, rules: Self.rules,
            formattedWith: .sortedKeys, context: context)
    }
}

/// A call that the `schedules` GraphQL endpoint refuses.
///
/// The endpoint gives each case in the `errors` list of a response, with its
/// ``code`` in `extensions.code`. The ``message`` tells how to correct the
/// call. An id that no schedule has is not an error: `schedule(id:)` gives
/// `null`.
enum SchedulesGraphError: CodedError, Equatable {
    /// `CATALOG_NOT_LOADED`: the host did not load the registry yet, thus the
    /// registry read no file.
    case catalogNotLoaded

    /// `SCHEDULE_EXISTS`: an add of an id that the layer holds, or a restore
    /// into a layer that holds the id live. The message tells what to do.
    case scheduleExists(message: String)

    /// `INVALID_SCHEDULE`: the input or the new file is not valid, or the
    /// schedule cannot do the call now. The message tells why.
    case invalidSchedule(message: String)

    /// A shared code of the tags design (`CatalogTags.Code`):
    /// `UNEDITABLE_FILE`, `INVALID_TAGS` or `FILE_FAILED`.
    case shared(code: String, message: String)

    /// The code of ``catalogNotLoaded``.
    static let catalogNotLoadedCode = "CATALOG_NOT_LOADED"

    /// Each code that the endpoint gives of its own, for the code check of
    /// the conventions (EXTRAS-9 rule 8): the codes of this type, then the
    /// codes of the search. The codes of the toolkit, for example
    /// `NOT_FOUND`, are not in the list.
    static var codes: [String] {
        [catalogNotLoadedCode] + SchedulesAliases.schedule.errorCodes.all
            + [CatalogTags.Code.uneditableFile, CatalogTags.Code.invalidTags, CatalogTags.Code.fileFailed]
            + AgentSearchError.codes
    }

    /// The code of the error.
    var code: String {
        switch self {
        case .catalogNotLoaded: Self.catalogNotLoadedCode
        case .scheduleExists: SchedulesAliases.schedule.errorCodes.exists
        case .invalidSchedule: SchedulesAliases.schedule.errorCodes.invalid
        case .shared(let code, _): code
        }
    }

    /// The message of the error: what is wrong, and how to correct the call.
    var message: String {
        switch self {
        case .catalogNotLoaded:
            "The schedules are not loaded yet. Send the query again after the host loads the registry."
        case .scheduleExists(let message), .invalidSchedule(let message), .shared(_, let message):
            message
        }
    }
}
