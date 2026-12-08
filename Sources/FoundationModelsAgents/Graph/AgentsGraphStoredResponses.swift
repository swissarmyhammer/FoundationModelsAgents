import FoundationModelsExtras
import GraphQL

/// The subscription of a document of the `agents` endpoint or of the
/// `schedules` endpoint: the change log that its root field reads, and the
/// cursor that it resumes after.
///
/// ``AgentsGraph/storedResponseCount(ofSubscription:variables:operationName:)``
/// and ``SchedulesGraph/storedResponseCount(ofSubscription:variables:operationName:)``
/// read it. `changes(after:)` gives one response for each entry of its
/// change log after the cursor. A cursor that the log cannot resume after
/// gives one response with `RESYNC_REQUIRED`, and with no cursor the stream
/// gives only the changes after its start.
struct AgentsGraphStoredResponses {
    /// The place in the change log that a subscription starts after.
    enum Start: Equatable {
        /// No cursor: only the changes after the start of the subscription.
        case live

        /// The cursor to resume after.
        case after(String)
    }

    /// The change log of the root field.
    let changeLog: ChangeLog<ChangedIDs>

    /// The place that the subscription starts after.
    let start: Start

    /// Reads the root field and the cursor of a subscription document.
    ///
    /// The name rewrite of the endpoint runs first, thus an alias such as
    /// `agentChanges` gives the canonical field `changes`.
    ///
    /// - Parameters:
    ///   - query: The subscription document.
    ///   - variables: The values of the variables of the document.
    ///   - operationName: The operation of the document, or `nil`.
    ///   - schema: The schema of the endpoint.
    ///   - rules: The rules of the name rewrite of the endpoint.
    ///   - changeLogs: The change log of each subscription field, by its
    ///     canonical name.
    /// - Returns: `nil` when the document does not parse, is not one
    ///   subscription with one root field of `changeLogs`, or gives a cursor
    ///   that is not a text: the endpoint then does not know the count.
    init?(
        query: String, variables: [String: Map], operationName: String?, schema: GraphQLSchema,
        rules: GraphQLNameRules, changeLogs: [String: ChangeLog<ChangedIDs>]
    ) {
        guard
            let rewritten = try? DocumentRewriter(for: schema, rules: rules)
                .rewrittenDocument(from: query, variables: variables, operationName: operationName),
            rewritten.ties.isEmpty,
            let document = try? parse(source: rewritten.text),
            let operation = Self.operation(named: operationName, in: document),
            operation.operation == .subscription,
            operation.selectionSet.selections.count == 1,
            let field = operation.selectionSet.selections.first as? Field,
            let changeLog = changeLogs[field.name.value],
            let start = Self.start(of: field, in: operation, variables: rewritten.variables)
        else {
            return nil
        }
        self.changeLog = changeLog
        self.start = start
    }

    /// The number of responses that the subscription stored when it started.
    ///
    /// The count reads the changes after the cursor up to the newest change
    /// of the log, and then stops. Thus it does not wait for a new change.
    ///
    /// - Returns: 0 with no cursor and with the cursor of the newest change,
    ///   1 for a cursor that the log cannot resume after, and else the count
    ///   of the changes after the cursor.
    func count() async -> Int {
        let newest = await changeLog.cursor
        guard case .after(let cursor) = start, cursor != newest else {
            return 0
        }
        var count = 0
        do {
            for try await entry in await changeLog.changes(after: cursor) {
                count += 1
                if entry.cursor == newest {
                    break
                }
            }
        } catch {
            // The log refused the cursor: the stream of the subscription
            // holds the one response with RESYNC_REQUIRED.
            return 1
        }
        return count
    }

    /// The operation of a document that a call runs.
    ///
    /// - Parameters:
    ///   - name: The name of the operation, or `nil` for the one operation of
    ///     the document.
    ///   - document: The document.
    /// - Returns: The operation, or `nil` when the document has no such
    ///   operation, or more than one with no name given.
    private static func operation(named name: String?, in document: Document) -> OperationDefinition? {
        let operations = document.definitions.compactMap { $0 as? OperationDefinition }
        guard let name else {
            return operations.count == 1 ? operations.first : nil
        }
        return operations.first { $0.name?.value == name }
    }

    /// The place that a subscription field starts after: the value of its
    /// `after` argument, or of the variable that the argument reads.
    ///
    /// - Parameters:
    ///   - field: The root field.
    ///   - operation: The operation of the field, for the default value of a
    ///     variable.
    ///   - variables: The values of the variables.
    /// - Returns: The start, or `nil` for a value that is not a text and not
    ///   null.
    private static func start(
        of field: Field, in operation: OperationDefinition, variables: [String: Map]
    ) -> Start? {
        guard let value = field.arguments.first(where: { $0.name.value == AgentsGraphAPI.cursorArgumentName })?.value
        else {
            return .live
        }
        guard let variable = value as? Variable else {
            return start(ofLiteral: value)
        }
        guard let given = variables[variable.name.value] else {
            let definition = operation.variableDefinitions.first { $0.variable.name.value == variable.name.value }
            return definition?.defaultValue.map(start(ofLiteral:)) ?? .live
        }
        switch given {
        case .null, .undefined:
            return .live
        case .string(let cursor):
            return .after(cursor)
        case .bool, .number, .array, .dictionary:
            return nil
        }
    }

    /// The place that a literal value of the `after` argument names.
    ///
    /// - Parameter value: The literal value.
    /// - Returns: The start, or `nil` for a value that is not a text and not
    ///   null.
    private static func start(ofLiteral value: Value) -> Start? {
        switch value {
        case let text as StringValue:
            return .after(text.value)
        case is NullValue:
            return .live
        default:
            return nil
        }
    }
}
