import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations

/// The operations `schedules`: they list, show, search, add, edit, turn on
/// and off, tag, start, and move to the Trash the schedules of the user layer
/// and the project layers (`<layer>/schedules/<id>/SCHEDULE.md`), with the
/// group `schedules` of the unified namespace.
///
/// It is not a model tool (step 5 of the tool plan, Extras
/// `docs/SHARED-SURFACES.md`, "The unified namespace"): each operation states
/// the exposure GraphQL only (`exposure: .graphQL`), so the model view is
/// empty, and a model reaches the schedules with the `graphql` tool. A host
/// mounts the group `schedules`, not a tool, and runs each operation with
/// ``perform(_:)``. A host makes it with
/// ``make(runner:machineName:sessionFolder:graph:)`` over the one
/// ``ScheduleRunner`` of its process, the display name of this Mac, and the
/// folder of the session.
///
/// Each item shows the state of the scheduler of this Mac
/// (``ScheduleRunner/state(of:)``): `ACTIVE`, `PAUSED`, `ENDED`, `UNASSIGNED`
/// or `OTHER_MACHINE`, the end reason, the next and the last firing, the last
/// result, and the counts. A schedule of another Mac shows `on another Mac`
/// with the one call that moves it here, and a schedule of this Mac shows the
/// display name of this Mac, never its id. A schedule file that did not load
/// stays in `list schedules` with its reason, and `list diagnostics` gives
/// each finding.
///
/// The noun has its own alias table, ``SchedulesAliases``, the catalog table
/// of Extras with the Trash. Each call goes to `operationTool`, the
/// `OperationTool` of the `Operations` runtime: it resolves the payload,
/// dispatches the operation, and gives the first page of `list schedules` for
/// a `show schedule` with no id.
public struct SchedulesTool: Sendable {
    /// The name of the operations: the tool of each operation that the gate
    /// and the field marks name.
    static let toolName = "schedules"

    /// The description of the operations: what the group `schedules` is.
    static let toolDescription =
        "The scheduled agents, in the group `schedules` of the `graphql` tool: each schedule starts an agent "
        + "with a prompt on its schedule, on one Mac."

    /// The tool that resolves and dispatches each operation.
    public let operationTool: OperationTool<SchedulesToolContext>

    /// The `schedules` endpoint of the host, or `nil` when the host gave
    /// none. The group `schedules` delegates to it.
    let graph: SchedulesGraph?

    /// Wraps `operationTool`.
    ///
    /// - Parameters:
    ///   - operationTool: The tool that resolves and dispatches each call.
    ///   - graph: The `schedules` endpoint of the host, or `nil`.
    private init(operationTool: OperationTool<SchedulesToolContext>, graph: SchedulesGraph?) {
        self.operationTool = operationTool
        self.graph = graph
    }

    /// Makes the operations `schedules` of one session.
    ///
    /// The tool reads the registry of `runner` at each call, thus a reload
    /// shows at once. The id of this Mac is ``ScheduleRunner/machine``: the
    /// tool writes it in place of the word `this` of `machine`, and of no
    /// `machine` in `add schedule`.
    ///
    /// - Parameters:
    ///   - runner: The one scheduler of the process. It gives the registry of
    ///     the schedules, the id of this Mac, the clock, and the state of each
    ///     schedule.
    ///   - machineName: The display name of this Mac, for example its
    ///     computer name. The answers show it in place of the id.
    ///   - sessionFolder: The folder of the session that holds the tool, or
    ///     `nil`. `add schedule` gives it as the `folder` of a new schedule of
    ///     the user layer.
    ///   - graph: The one `schedules` endpoint of the host
    ///     (``SchedulesGraph``), or `nil`. With the endpoint, the tool gives
    ///     the group `schedules` in `graphQLGroups`. The default is `nil`: no
    ///     group.
    /// - Returns: The operations. A host mounts their group, not a tool.
    /// - Throws: The error of `OperationTool.init` or of the schema builder.
    public static func make(
        runner: ScheduleRunner, machineName: String, sessionFolder: URL?, graph: SchedulesGraph? = nil
    ) throws -> SchedulesTool {
        let context = SchedulesToolContext(runner: runner, machineName: machineName, sessionFolder: sessionFolder)
        return SchedulesTool(
            operationTool: try OperationTool(
                name: toolName, description: toolDescription, context: context, operations: operations,
                resolver: operationResolver),
            graph: graph)
    }

    /// The resolver of the `op` of a call: the noun `schedule`, and no
    /// proposal for a call with no `op` (``noProposedOp``).
    static var operationResolver: OperationResolver {
        OperationResolver(nouns: [SchedulesAliases.schedule], inferOp: { _ in noProposedOp })
    }

    /// The operations of the tool, in tool order.
    static let operations: [AnyOperation<SchedulesToolContext>] = [
        AnyOperation(SchedulesList.self),
        AnyOperation(SchedulesShow.self),
        AnyOperation(SchedulesSearch.self),
        AnyOperation(SchedulesListDiagnostics.self),
        AnyOperation(SchedulesAdd.self),
        AnyOperation(SchedulesEdit.self),
        AnyOperation(SchedulesTrash.self),
        AnyOperation(SchedulesRestore.self),
        AnyOperation(SchedulesEmptyTrash.self),
        AnyOperation(SchedulesEnable.self),
        AnyOperation(SchedulesDisable.self),
        AnyOperation(SchedulesTag.self),
        AnyOperation(SchedulesUntag.self),
        AnyOperation(SchedulesStart.self)
    ]

    /// The op that the inference hook of the resolver proposes for a call
    /// with no `op`. It names no operation, thus the resolver gives the
    /// corrective of an unknown op: a call with no op must not write a
    /// schedule or start a run.
    static let noProposedOp = ""
}

/// The operations of this value as descriptors, and a direct dispatch with
/// `perform(_:)`, through `operationTool`. `perform(_:)` runs each operation,
/// as the resolver of a field of the group `schedules` does.
extension SchedulesTool {
    /// One descriptor for each operation, in tool order.
    public var operationDescriptors: [OperationDescriptor] {
        operationTool.operationDescriptors
    }

    /// Dispatches one operation through `operationTool` and throws each
    /// refusal.
    ///
    /// - Parameter arguments: The payload with the `op` key and the fields
    ///   of one operation.
    /// - Returns: The plain-text answer of the operation.
    /// - Throws: Whatever `OperationTool.perform(_:)` throws.
    public func perform(_ arguments: GeneratedContent) async throws -> String {
        OperationAnswer.plainText(of: try await operationTool.perform(arguments))
    }
}
