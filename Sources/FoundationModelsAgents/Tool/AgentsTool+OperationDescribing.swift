import FoundationModels
import FoundationModelsExtras
import Operations

/// A host that holds only `any Tool` gets the operations of this tool as
/// descriptors, the operation of a model call, and a direct dispatch with
/// `perform(_:)`, through `operationTool`.
///
/// The shared `OperationLookup` of Extras finds the tool through this
/// conformance. A rule gate and the delegation hint of the Router then get
/// the declared operation of a call, for example `start agent` for the short
/// model form `start`, the synonym `run agent`, and the family word `run`.
extension AgentsTool: OperationDescribing {
    /// One descriptor for each operation of the grant of the tool, in tool
    /// order.
    public var operationDescriptors: [OperationDescriptor] {
        operationTool.operationDescriptors
    }

    /// Dispatches one operation through `operationTool` and throws each
    /// refusal.
    ///
    /// The payload goes the path of `call(arguments:)`
    /// (``answer(to:through:)``). Each corrective of that path is an
    /// ``AgentsToolRefusal``.
    ///
    /// - Parameter arguments: The payload with the `op` key and the fields
    ///   of one operation.
    /// - Returns: The plain-text answer of the operation.
    /// - Throws: ``AgentsToolRefusal`` for a corrective of the tool, or
    ///   whatever `OperationTool.perform(_:)` throws.
    public func perform(_ arguments: GeneratedContent) async throws -> String {
        switch try await answer(to: arguments, through: operationTool.perform) {
        case .corrective(let text):
            throw AgentsToolRefusal(message: text)
        case .answer(let text):
            return text
        }
    }

    /// The descriptor of the operation that `call(arguments:)` runs for
    /// `arguments`, or `nil` when the payload alone gives a corrective.
    ///
    /// The payload goes the first step of a call (``callStep(of:)``): an op
    /// on a schedule and a call that names two agents give `nil`. The
    /// resolver of `operationTool` then gives the operation of the resolved
    /// payload, with the noun aliases of the tool and the verb families of
    /// Extras. Thus `start`, `run agent`, `use agent` and `run` each give
    /// `start agent`.
    ///
    /// The check of the agent of a run reads the runs, thus it is not here: a
    /// call on a run that names another agent gives the operation of the
    /// call, and the call then gives its corrective.
    ///
    /// - Parameter arguments: The payload of the model call.
    /// - Returns: The descriptor, or `nil`.
    public func operationDescriptor(for arguments: GeneratedContent) -> OperationDescriptor? {
        guard case .resolved(let resolved) = Self.callStep(of: arguments) else {
            return nil
        }
        return operationTool.operationDescriptor(for: resolved)
    }
}

/// A corrective of the `agents` tool that ``AgentsTool/perform(_:)`` throws:
/// the text that `call(arguments:)` gives to the model for the same payload.
struct AgentsToolRefusal: Error, CustomStringConvertible {
    /// The text of the corrective.
    let message: String

    /// The text of the corrective.
    var description: String {
        message
    }
}
