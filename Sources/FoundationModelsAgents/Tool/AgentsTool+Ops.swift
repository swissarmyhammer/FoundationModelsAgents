import FoundationModels
import FoundationModelsExtras
import Operations

// The ops that the `agents` tool reads before the resolver of the operations.
//
// The resolver reads a verb and a noun by themselves. It does not read the
// other fields of the call to choose an operation, and it does not read an op
// of two words with no separator.

extension AgentsTool {
    /// A noun of the tool that has an operation that lists its items and an
    /// operation that shows one item.
    private struct ShownNoun {
        /// The op that lists the items.
        let listOp: String

        /// The op that shows one item.
        let showOp: String

        /// The ops of the verb `show` with the singular, as
        /// ``AgentsTool/compactOps(ofVerbs:nouns:in:)`` gives them.
        let singularOps: Set<String>

        /// The ops of the verb `show` with the plural, as
        /// ``AgentsTool/compactOps(ofVerbs:nouns:in:)`` gives them.
        let pluralOps: Set<String>

        /// The keys that name one item, normalized
        /// (``AgentsTool/normalizedKey(_:)``).
        let idKeys: Set<String>

        /// Makes the value of one noun.
        ///
        /// - Parameters:
        ///   - table: The alias table of the noun.
        ///   - listOp: The op that lists the items.
        ///   - showOp: The op that shows one item.
        ///   - idNames: The aliases of the `id` of the operation that shows
        ///     one item.
        init(_ table: NounAliasTable, listOp: String, showOp: String, idNames: [String]) {
            self.listOp = listOp
            self.showOp = showOp
            singularOps = AgentsTool.compactOps(ofVerbs: [ShowAgent.verb], nouns: [table.singular])
            pluralOps = AgentsTool.compactOps(ofVerbs: [ShowAgent.verb], nouns: [table.plural])
            idKeys = Set(([AgentsAliases.idParameter] + idNames).map(AgentsTool.normalizedKey))
        }
    }

    /// The nouns whose items the tool lists and shows.
    private static let shownNouns = [
        ShownNoun(
            AgentsAliases.agent, listOp: ListAgents.opString, showOp: ShowAgent.opString,
            idNames: AgentsAliases.agentNames)
    ]

    /// The verb of the old operation `schedule agent`.
    private static let scheduleVerb = "schedule"

    /// The ops of the old `schedule agent`, as
    /// ``compactOps(ofVerbs:nouns:in:)`` gives them, with the verb alone: the
    /// work of `add schedule`.
    private static let scheduleAgentOps = compactOps(
        ofVerbs: [scheduleVerb], nouns: AgentsAliases.agent.allNouns + [""])

    /// The schedule operation for each op on a schedule that a model
    /// writes, as ``compactOps(ofVerbs:nouns:in:)`` gives it: each operation
    /// of the `schedules` tool on the noun `schedule`, with the verb aliases and the
    /// noun names of ``SchedulesAliases/schedule``. For example
    /// `cancelschedule` gives `trash schedule`, and `pauseschedule` gives
    /// `disable schedule`.
    private static let schedulesToolOps: [String: String] = {
        let table = SchedulesAliases.schedule
        let pairs = SchedulesTool.operations.filter { table.allNouns.contains($0.noun) }.flatMap { operation in
            compactOps(ofVerbs: [operation.verb], nouns: table.allNouns, in: table).map { ($0, operation.opString) }
        }
        return Dictionary(pairs) { first, _ in first }
    }()

    /// Gives the corrective of an op on a schedule: each schedule operation is
    /// in GraphQL only, in the group `schedules`, and this tool has no
    /// schedule operation.
    ///
    /// The op names the noun `schedule` in each number, with each separator
    /// or none and in each word order, or it is the old `schedule agent`.
    /// The corrective is the GraphQL-only text of Extras for the schedule
    /// operation that does the work of the call (``schedulesToolOps``):
    /// `schedule agent` gives `add schedule`. An op on a schedule that no
    /// schedule operation does gives the corrective with no operation.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: The corrective, or `nil` when the op does not name a
    ///   schedule.
    static func scheduleCorrective(in arguments: GeneratedContent) -> AgentsToolRefusal? {
        guard case .structure(let properties, _) = arguments.kind,
            let op = explicitOp(of: properties).map(compactOp)
        else {
            return nil
        }
        if scheduleAgentOps.contains(op) {
            return .unknownOperation(AgentsToolText.onASchedule(op: SchedulesAdd.opString))
        }
        if let scheduleOp = schedulesToolOps[op] {
            return .unknownOperation(AgentsToolText.onASchedule(op: scheduleOp))
        }
        let nouns = SchedulesAliases.schedule.allNouns
        guard nouns.contains(where: { op.hasPrefix($0) || op.hasSuffix($0) }) else {
            return nil
        }
        return .unknownOperation(AgentsToolText.onASchedule(op: nil))
    }

    /// The ops of the verb `show` with the noun `diagnostics`, in the two
    /// numbers. A diagnostic has no `id`, thus each op gives
    /// `list diagnostics`.
    private static let showDiagnosticsOps = compactOps(
        ofVerbs: [ShowAgent.verb], nouns: ["diagnostic", ListDiagnostics.noun])

    /// Gives the payload with the op of the operation that the tool runs, for
    /// the ops that need more than the resolver reads.
    ///
    /// The rule of `show` is the same for each noun (D251):
    ///
    /// - The plural with no `id` gives the list: `show agents` is
    ///   `list agents`.
    /// - The plural with an `id` gives the item: `show agents` is then
    ///   `show agent`.
    /// - The singular gives the item. With no `id`, the shared tool of Extras
    ///   gives the first page of the list. A blank `id` is a given `id`, and
    ///   the show refuses it with the corrective of the missing `id`.
    /// - `show diagnostics` is `list diagnostics`.
    ///
    /// The aliases of the verb and of the `id`, the reverse word order, and
    /// each separator or none follow the same rule. When an alias of the `id`
    /// has a value, the payload loses each blank `id`, thus the alias names
    /// the item. With the plural, a blank `id` is no `id`.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: The payload with the op of the operation, or `arguments`
    ///   with no change.
    static func resolvingOp(in arguments: GeneratedContent) -> GeneratedContent {
        guard case .structure(let properties, let orderedKeys) = arguments.kind,
            let op = explicitOp(of: properties).map(compactOp)
        else {
            return arguments
        }
        if showDiagnosticsOps.contains(op) {
            return payload(of: properties, orderedKeys: orderedKeys, withOp: ListDiagnostics.opString)
        }
        guard let noun = shownNouns.first(where: { $0.singularOps.contains(op) || $0.pluralOps.contains(op) }) else {
            return arguments
        }
        let fields = properties.filter { key, value in !(noun.idKeys.contains(normalizedKey(key)) && isBlank(value)) }
        let namesItem = fields.keys.contains { key in noun.idKeys.contains(normalizedKey(key)) }
        guard noun.pluralOps.contains(op) else {
            return payload(of: namesItem ? fields : properties, orderedKeys: orderedKeys, withOp: noun.showOp)
        }
        return payload(of: fields, orderedKeys: orderedKeys, withOp: namesItem ? noun.showOp : noun.listOp)
    }

    /// Makes a payload with a different op.
    ///
    /// - Parameters:
    ///   - properties: The fields of the payload.
    ///   - orderedKeys: The order of the keys. A key with no field is left
    ///     out.
    ///   - op: The op of the new payload.
    /// - Returns: The payload.
    private static func payload(
        of properties: [String: GeneratedContent], orderedKeys: [String], withOp op: String
    ) -> GeneratedContent {
        var fields = properties
        fields[OperationKeys.opFieldName] = GeneratedContent(op)
        return GeneratedContent(
            kind: .structure(properties: fields, orderedKeys: orderedKeys.filter { fields[$0] != nil }))
    }

    /// Tells if a field of a payload gives no value: `null`, or a string with
    /// no text.
    ///
    /// - Parameter value: The value of the field.
    /// - Returns: `true` for a field with no value.
    private static func isBlank(_ value: GeneratedContent) -> Bool {
        switch value.kind {
        case .null:
            true
        case .string(let text):
            !AgentDefinitionRules.holdsText(text)
        default:
            false
        }
    }
}
