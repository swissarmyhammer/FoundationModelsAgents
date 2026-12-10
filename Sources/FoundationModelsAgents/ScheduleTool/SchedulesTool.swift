import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations

/// The `schedules` tool: the operations that list, show, search, add, edit,
/// turn on and off, tag, start, and move to the Trash the schedules of the
/// user layer and the project layers (`<layer>/schedules/<id>/SCHEDULE.md`).
///
/// Each operation is in GraphQL only (`exposure: .graphQL`): the model view
/// of the tool is empty, and `operationTool.hasModelOperations` is `false`.
/// A host does not mount the tool for a model. The group `schedules` has
/// each operation.
///
/// The tool is not a direct tool of a session by default: a host that wants
/// it registers it. A host makes it with ``make(runner:machineName:sessionFolder:)``
/// over the one ``ScheduleRunner`` of its process, the display name of this
/// Mac, and the folder of the session that holds the tool.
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
/// dispatches the operation, gives the first page of `list schedules` for a
/// `show schedule` with no id, and keeps the retry cap. A call with no `op`
/// runs no operation.
public struct SchedulesTool: Tool {
    /// The raw payload: an `op` and the fields of one operation.
    public typealias Arguments = GeneratedContent

    /// The answer of the operation, or a corrective message.
    public typealias Output = String

    /// The model-facing name of the tool.
    static let toolName = "schedules"

    /// The fixed description of the tool.
    static let toolDescription =
        "Manage the scheduled agents: each schedule starts an agent with a prompt on its schedule, on one Mac. "
        + "List, show and search the schedules, add and edit them, enable and disable them, tag them, start one "
        + "now, and move them to the Trash. Each schedule shows its state on this Mac."

    /// The tool that resolves and dispatches each call.
    public let operationTool: OperationTool<SchedulesToolContext>

    /// The fused schema of the model view of the operations. Each operation
    /// is in GraphQL only, thus the schema is an empty object, with no `op`.
    /// The same value as `operationTool`.
    public var parameters: GenerationSchema {
        operationTool.parameters
    }

    /// The `schedules` endpoint of the host, or `nil` when the host gave
    /// none. The group `schedules` delegates to it.
    let graph: SchedulesGraph?

    /// The model-facing name of the tool: `schedules`.
    public var name: String {
        operationTool.name
    }

    /// The description that the model reads.
    public var description: String {
        operationTool.description
    }

    /// Whether FoundationModels puts `parameters` into the prompt. The same
    /// value as `operationTool`.
    public var includesSchemaInInstructions: Bool {
        operationTool.includesSchemaInInstructions
    }

    /// Wraps `operationTool`.
    ///
    /// - Parameters:
    ///   - operationTool: The tool that resolves and dispatches each call.
    ///   - graph: The `schedules` endpoint of the host, or `nil`.
    private init(operationTool: OperationTool<SchedulesToolContext>, graph: SchedulesGraph?) {
        self.operationTool = operationTool
        self.graph = graph
    }

    /// Makes the `schedules` tool of one session.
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
    /// - Returns: The tool, ready to register on a session.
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

    /// Resolves `arguments` to one operation and dispatches it through
    /// `operationTool`.
    ///
    /// Each operation gives plain text, and `OperationTool` encodes it as a
    /// JSON string. This call decodes that string, thus the model reads the
    /// text itself. A corrective of the resolver is plain text already, and
    /// the call gives it as it is.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: The plain-text answer of the operation, or a corrective
    ///   message.
    /// - Throws: The error of `OperationTool.call(arguments:)`.
    public func call(arguments: GeneratedContent) async throws -> String {
        OperationAnswer.plainText(of: try await operationTool.call(arguments: arguments))
    }
}

/// A host that holds only `any Tool` gets the operations of this tool as
/// descriptors, the operation of a model call, and a direct dispatch with
/// `perform(_:)`, through `operationTool`.
///
/// The shared `OperationLookup` of Extras finds the tool through this
/// conformance. It classifies a model call, and each operation of the tool is
/// in GraphQL only, thus a model call gives no operation. `perform(_:)` runs
/// each operation, as the resolver of a field of the group `schedules` does.
extension SchedulesTool: OperationDescribing {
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

    /// The descriptor of the operation that `call(arguments:)` runs for
    /// `arguments`: the descriptor that the resolver of `operationTool`
    /// gives through the model view, as Extras' rule is. Each operation is in
    /// GraphQL only, thus a model call gives `nil`.
    ///
    /// - Parameter arguments: The payload of the model call.
    /// - Returns: The descriptor, or `nil` when the tool refuses the call.
    public func operationDescriptor(for arguments: GeneratedContent) -> OperationDescriptor? {
        operationTool.operationDescriptor(for: arguments)
    }
}
