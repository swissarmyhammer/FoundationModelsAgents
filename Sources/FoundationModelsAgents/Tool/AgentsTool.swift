import Foundation
import FoundationModels
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Operations

/// The `agents` tool: the operations that let a model delegate a task to an
/// agent, add, edit and trash agents, and send messages to a run and to its
/// caller.
///
/// Each operation states its exposure. A model sees the model view of the
/// tool: `search agents`, `start agent`, `check agent`, `cancel agent`,
/// `send agent` and `send caller`. Each other operation is in GraphQL only:
/// the group `agents` has it, and the tool does not resolve it.
///
/// A model reads the name, the description, and the schema of a tool before
/// it plans. `description` holds the fixed sentences on delegation, then the
/// agents that the tool can start (`AgentsToolDescription`). `parameters` is
/// the fused schema of the model view (`SchemaFusion` of `Operations`). Its
/// `name` field is a plain string, not an enum of the agent names: an enum is
/// fixed when the tool is made, thus the model could not start an agent that a
/// reload adds. The schema has no root description, because `description`
/// holds the agent list already.
///
/// The description is fixed when `make(context:catalogCharacterLimit:)`
/// makes the tool, thus the tool definition stays the same for the whole
/// session. Each call reads the live catalog: an agent that a reload adds is
/// in `list agents`, and `start agent` starts it. A name that the catalog
/// does not have gets the unknown-agent corrective. A host makes a new tool
/// for each session and each run.
///
/// The tool is `CatalogNoticing`: each session that mounts it joins its
/// ``catalogNoticeBoard``. A reload that changes the agents that the tool can
/// start posts one `CatalogChangeNotice` to each of those sessions
/// (`AgentCatalogNotices`). A host that closes the session of the tool calls
/// ``stopFollowing()``.
///
/// The tool is also `AgentLaunching`: a host that casts it reads the agents
/// that it can start now (``launchableAgents()``), for example to name one in
/// a hint.
///
/// The tool is also `GraphQLEndpointTool`: its `graphQLEndpoints` is one
/// endpoint, the `agents` endpoint (``AgentsGraph``) over the registry of
/// `context.runner`, thus the model and a client read one catalog. A host
/// finds it with `tool as? any GraphQLEndpointTool`. The registry makes the
/// endpoint one time (EXTRAS-9 rule 1), thus each tool over one registry, of
/// each session and each run, gives the same instance. The model sends no
/// GraphQL text to the tool: its name, description and schema stay the same.
///
/// Each call goes to `operationTool`, the `OperationTool` of the `Operations`
/// runtime. It resolves the payload, dispatches the operation, and keeps the
/// retry cap.
///
/// In a Router session each call runs with the mount of its operation
/// (``mount(for:)``). `start agent` is a background call: the body waits for
/// the run that it started. A run that ends in the settle period of the
/// session gives its final message to the model as the answer of the call. A
/// run that continues gives the pending envelope of the Router, and its
/// final message comes to the caller as mail when the run ends. The tool
/// states no `inlineSettleGrace` of its own. `list agents`, `show agent`,
/// `search agents`, `check agent`, `cancel agent`, `add agent`, `edit agent`,
/// `trash agent`, `restore agent`, `empty trash`, `enable agent`,
/// `disable agent`, `list diagnostics`, `send agent`, and `send caller` are
/// synchronous calls: their real answer
/// comes back in band.
///
/// The tool is also `OperationDescribing`: the shared `OperationLookup` of
/// Extras finds it, and gives the declared operation of a call, for example
/// `start agent` for the short model form `start` and the synonym
/// `run agent`.
///
/// This tool is not a code-mode surface: it is not `ForkableTool`. A host
/// registers it directly on its session.
public struct AgentsTool: Tool {
    /// The raw payload: an `op` and the fields of one operation.
    public typealias Arguments = GeneratedContent

    /// The answer of the operation, or a corrective message.
    public typealias Output = String

    /// The tool that resolves and dispatches each call.
    public let operationTool: OperationTool<AgentsToolContext>

    /// The fused schema of the model view of the operations: each operation
    /// whose exposure includes the tool. The same value as `operationTool`.
    public var parameters: GenerationSchema {
        operationTool.parameters
    }

    /// The shared context of the operations.
    let context: AgentsToolContext

    /// The notices of the catalog changes after the tool was made.
    let notices: AgentCatalogNotices

    /// The one `agents` endpoint of the registry of `context.runner`.
    let endpoint: AgentsGraph

    /// Wraps `operationTool`.
    ///
    /// - Parameters:
    ///   - operationTool: The tool that resolves and dispatches each call.
    ///     Its description is the description of this tool.
    ///   - context: The shared context of the operations.
    ///   - notices: The notices of the catalog changes after the tool was
    ///     made.
    ///   - endpoint: The one `agents` endpoint of the registry of
    ///     `context.runner`.
    init(
        operationTool: OperationTool<AgentsToolContext>, context: AgentsToolContext, notices: AgentCatalogNotices,
        endpoint: AgentsGraph
    ) {
        self.operationTool = operationTool
        self.context = context
        self.notices = notices
        self.endpoint = endpoint
    }

    /// The model-facing name of the tool: `agents`.
    public var name: String {
        operationTool.name
    }

    /// The description that the model reads: the fixed sentences and the
    /// agents, or the short text of a tool with only the message operations.
    /// The tool of a run that has a caller adds the caller sentence.
    public var description: String {
        operationTool.description
    }

    /// Whether FoundationModels puts `parameters` into the prompt. The same
    /// value as `operationTool`.
    public var includesSchemaInInstructions: Bool {
        operationTool.includesSchemaInInstructions
    }

    /// Makes the `agents` tool over `context`.
    ///
    /// The grant of `context` selects the operations of the tool:
    ///
    /// - `full`: each operation. The tool reads the catalog of
    ///   `context.runner` one time, here. It keeps the model-visible agents
    ///   that `context.allowedNames` permits, in catalog order. These agents
    ///   go into the description, after the guidance of the group `agents`,
    ///   which names the management of the agents in GraphQL. The tool subscribes to the reloads of the
    ///   registry before that read, and posts a notice for each later change.
    /// - `messagingOnly`: only the message operations. The tool does not
    ///   read the catalog, its short description names no agent, and it
    ///   posts no notice.
    ///
    /// Each grant gives the `agents` endpoint of the registry in
    /// `graphQLEndpoints`. The endpoint reads the catalog of the session
    /// folder, not the grant of the model: a host lists the endpoint of the
    /// session folder, not the endpoint of one run.
    ///
    /// - Parameters:
    ///   - context: The shared context of the operations.
    ///   - catalogCharacterLimit: The most characters that the agent list of
    ///     the description can have. The default is `nil`: the full list. See
    ///     `AgentsToolDescription` for the forms that make a large catalog
    ///     fit. A tool with only the message operations has no agent list.
    /// - Returns: The tool, ready to register on a session.
    /// - Throws: ``AgentRunnerError/catalogNotLoaded`` for each operation
    ///   before the first `AgentRegistry.load()` of the registry of
    ///   `context.runner`, or the error of `OperationTool.init`, of the
    ///   schema builder, or of the schema builder of the endpoint.
    public static func make(
        context: AgentsToolContext,
        catalogCharacterLimit: Int? = nil
    ) async throws -> AgentsTool {
        switch context.grant {
        case .full:
            guard context.runner.registry.isLoaded else {
                throw AgentRunnerError.catalogNotLoaded
            }
            let reloads = context.runner.registry.onReload
            let agents = context.startableAgents()
            // The group `agents` marks no field with an operation of the tool, thus the guidance names each
            // standard field of the group, with or without the operations of the tool.
            let description = AgentsToolDescription.make(
                agents: agents.map(AgentsToolDescription.Entry.init), characterLimit: catalogCharacterLimit,
                groupGuidance: try context.runner.registry.agentsGraph().catalogGroup.toolGuidance())
            let notices = AgentCatalogNotices(context: context, known: agents, reloads: reloads)
            return try make(context: context, description: description, notices: notices)
        case .messagingOnly:
            let notices = AgentCatalogNotices(context: context, known: [], reloads: AsyncStream { $0.finish() })
            return try make(context: context, description: AgentsToolDescription.messaging, notices: notices)
        }
    }

    /// Makes the `agents` tool over `context` with the operations of its
    /// grant (``operations(of:)``).
    ///
    /// When the run of the tool has a caller, the description ends with the
    /// caller sentence (``AgentsToolDescription/addingCaller(to:callerID:)``).
    ///
    /// The tool gives the one `agents` endpoint of the registry of
    /// `context.runner` (``AgentRegistry/agentsGraph()``). It makes no
    /// endpoint of its own.
    ///
    /// - Parameters:
    ///   - context: The shared context of the operations.
    ///   - description: The description of the grant.
    ///   - notices: The notices of the catalog changes after the tool was
    ///     made.
    /// - Returns: The tool.
    /// - Throws: The error of `OperationTool.init`, of the schema builder, or
    ///   of the schema builder of the endpoint.
    private static func make(
        context: AgentsToolContext, description: String, notices: AgentCatalogNotices
    ) throws -> AgentsTool {
        let callerID = context.callerLink?.sessionID
        let operationTool = try OperationTool(
            name: ToolVocabulary.agentsToolName,
            description: AgentsToolDescription.addingCaller(to: description, callerID: callerID),
            context: context,
            operations: operations(of: context.grant),
            resolver: operationResolver
        )
        return AgentsTool(
            operationTool: operationTool, context: context, notices: notices,
            endpoint: try context.runner.registry.agentsGraph())
    }

    /// Gives the operations of a tool with `grant`, in tool order.
    ///
    /// The `agents` endpoint describes the full list too, for the marks of
    /// its fields (``AgentsGraph/fieldMarks``), thus the marks and the tool
    /// read one list.
    ///
    /// - Parameter grant: The grant of the tool.
    /// - Returns: The message operations for
    ///   ``AgentsToolContext/Grant/messagingOnly``. For
    ///   ``AgentsToolContext/Grant/full``, the operations that list, show,
    ///   search, start, check, and cancel agents, then the operations that add, edit,
    ///   remove, enable, and disable agents, then the operation that lists the diagnostics of
    ///   the catalog, then the message operations. A child run with an
    ///   `Agent` grant has the full grant, thus it can write agents too: AG-9
    ///   and D87 put no gate on the writes. The schedules are in the
    ///   `schedules` tool (``SchedulesTool``).
    static func operations(of grant: AgentsToolContext.Grant) -> [AnyOperation<AgentsToolContext>] {
        let messageOperations = [AnyOperation(SendAgent.self), AnyOperation(SendCaller.self)]
        switch grant {
        case .full:
            return [
                AnyOperation(ListAgents.self),
                AnyOperation(ShowAgent.self),
                AnyOperation(SearchAgents.self),
                AnyOperation(StartAgent.self),
                AnyOperation(CheckAgent.self),
                AnyOperation(CancelAgent.self),
                AnyOperation(AddAgent.self),
                AnyOperation(EditAgent.self),
                AnyOperation(TrashAgent.self),
                AnyOperation(RestoreAgent.self),
                AnyOperation(EmptyTrash.self),
                AnyOperation(EnableAgent.self),
                AnyOperation(DisableAgent.self),
                AnyOperation(TagAgent.self),
                AnyOperation(UntagAgent.self),
                AnyOperation(ListDiagnostics.self)
            ] + messageOperations
        case .messagingOnly:
            return messageOperations
        }
    }

    /// The resolver of the operations of the tool: the noun tables of the
    /// tool, its noun aliases, and its inference of an op. The `agents`
    /// endpoint describes the operations with it too, thus the parameters
    /// have the same aliases.
    static var operationResolver: OperationResolver {
        OperationResolver(nouns: AgentsAliases.toolNouns, nounAliases: nounAliases, inferOp: resolverProposal(of:))
    }

    /// The noun aliases of the tool that no table of
    /// ``AgentsAliases/toolNouns`` gives: `parent` → `caller`. Thus
    /// `send parent` gives `send caller`.
    static let nounAliases: [String: String] = [
        "parent": SendCaller.noun
    ]

    /// Resolves `arguments` to one operation and dispatches it through
    /// `operationTool`. ``callStep(of:)`` reads the payload first, and
    /// ``answer(to:through:)`` gives the corrective or the answer.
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
        switch try await answer(to: arguments, through: operationTool.call(arguments:)) {
        case .corrective(let refusal):
            refusal.toolAnswer
        case .answer(let text):
            text
        }
    }

    /// Gives the result of a call of `arguments`, which `call(arguments:)`
    /// and `perform(_:)` share: the corrective of ``callStep(of:)``, the
    /// corrective of ``runAgentMismatch(in:)``, or the plain-text answer of
    /// `dispatch` for the resolved payload.
    ///
    /// - Parameters:
    ///   - arguments: The payload of the model.
    ///   - dispatch: Runs the resolved payload through `operationTool`.
    /// - Returns: The corrective or the answer.
    /// - Throws: The error of `dispatch`.
    func answer(
        to arguments: GeneratedContent, through dispatch: (GeneratedContent) async throws -> String
    ) async throws -> AgentsCallAnswer {
        // The body of a background call ends here, also when it added no run:
        // a corrective, a setup failure, or a payload that names no operation.
        defer {
            if let call = ToolContext.current {
                context.startedRuns.close(call: call.completionToken)
            }
        }
        switch Self.callStep(of: arguments) {
        case .corrective(let refusal):
            return .corrective(refusal)
        case .resolved(let resolved):
            if let mismatch = await runAgentMismatch(in: resolved) {
                return .corrective(mismatch)
            }
            return .answer(OperationAnswer.plainText(of: try await dispatch(resolved)))
        }
    }

    /// Gives the first step of a call of `arguments`: the corrective that
    /// the payload alone causes, or the payload with the op of
    /// ``resolvingOp(in:)``.
    ///
    /// An op on a schedule gets the corrective of ``scheduleCorrective(in:)``,
    /// and a call that names two agents the corrective of
    /// ``agentNameConflict(in:)``. Neither reads the runs, thus
    /// `operationDescriptor(for:)` also uses this step.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: The corrective, or the resolved payload.
    static func callStep(of arguments: GeneratedContent) -> AgentsCallStep {
        if let corrective = scheduleCorrective(in: arguments) {
            return .corrective(corrective)
        }
        let resolved = resolvingOp(in: arguments)
        if let conflict = agentNameConflict(in: resolved) {
            return .corrective(conflict)
        }
        return .resolved(resolved)
    }

    /// The ops of `list agents` and `search agents` with the singular and the
    /// plural noun, as ``compactOps(ofVerbs:nouns:in:)`` gives them, also with
    /// the verb alias `find`. These operations take no agent.
    private static let allAgentsOps = compactOps(
        ofVerbs: [ListAgents.verb, SearchAgents.verb], nouns: AgentsAliases.agent.allNouns)

    /// The ops whose `id` is the id of an agent of the catalog:
    /// `show agent`, `add agent`, `edit agent`, `trash agent`,
    /// `restore agent`, `enable agent`, `disable agent`, `tag agent` and
    /// `untag agent`, as ``compactOps(ofVerbs:nouns:in:)`` gives them. A verb
    /// alone is also such an op: no operation of a different noun has one of
    /// these verbs, thus the resolver accepts the verb alone.
    private static let agentIDOps = compactOps(
        ofVerbs: [
            ShowAgent.verb, AddAgent.verb, EditAgent.verb, TrashAgent.verb, RestoreAgent.verb, EnableAgent.verb,
            DisableAgent.verb, TagAgent.verb, UntagAgent.verb
        ],
        nouns: AgentsAliases.agent.allNouns + [""])

    /// The ops of ``agentIDOps`` whose `name` is the display name, not the
    /// id: `add agent` and `edit agent`, and `add` and `edit` alone.
    private static let displayNameOps = compactOps(
        ofVerbs: [AddAgent.verb, EditAgent.verb], nouns: AgentsAliases.agent.allNouns + [""])

    /// Gives each op of some verbs and nouns with no separator, in the two
    /// word orders that the resolver accepts.
    ///
    /// - Parameters:
    ///   - verbs: The canonical verbs. The aliases of each verb in `table`,
    ///     and the verbs of its shared family (`VerbFamilies` of Extras, for
    ///     example `run` for `start`), are included.
    ///   - nouns: The nouns.
    ///   - table: The table of the aliases of the verbs. The default is
    ///     ``AgentsAliases/agent``.
    /// - Returns: The ops, for example `trashagent`, `agenttrash` and
    ///   `removeagent`.
    static func compactOps(
        ofVerbs verbs: [String], nouns: [String], in table: NounAliasTable = AgentsAliases.agent
    ) -> Set<String> {
        let words = verbs.flatMap { verb in [verb] + table.verbs[verb, default: []] + VerbFamilies.family(of: verb) }
        return Set(words.flatMap { verb in nouns.flatMap { noun in [verb + noun, noun + verb] } })
    }

    /// Gives an op as ``compactOps(ofVerbs:nouns:in:)`` writes it: in lowercase,
    /// with no separator.
    ///
    /// - Parameter op: The op of a payload, for example `Remove_Agent`.
    /// - Returns: The op, for example `removeagent`.
    static func compactOp(_ op: String) -> String {
        normalizedKey(op).filter { !$0.isWhitespace }
    }

    /// Gives the keys that name the agent in a call of `op`. Two different
    /// values in these keys are a conflict.
    ///
    /// The `id` is one of the keys only for ``agentIDOps``. The `id` of
    /// `check agent`, `cancel agent` and `send agent` is the id of a run, thus
    /// it can differ from the name of the agent. `name` is not one of the keys
    /// for ``displayNameOps``.
    ///
    /// - Parameter op: The op of the payload.
    /// - Returns: The keys, or `nil` when the op takes no agent.
    private static func agentKeys(ofOp op: String) -> [String]? {
        let compactOp = Self.compactOp(op)
        guard !displayNameOps.contains(compactOp) else {
            return AgentsAliases.idKeys
        }
        guard !agentIDOps.contains(compactOp) else {
            return [AgentsAliases.idParameter] + AgentsAliases.agentNames
        }
        let nouns = AgentsAliases.agent.allNouns
        guard nouns.contains(where: { compactOp.hasSuffix($0) || compactOp.hasPrefix($0) }),
            !allAgentsOps.contains(compactOp)
        else {
            return nil
        }
        return AgentsAliases.agentNames
    }

    /// Gives the corrective for a call of an op on one agent that names two
    /// different agents, for example `name` and `agent`. The resolver of the
    /// operations takes the canonical key and drops the alias, thus without
    /// this check the call would run the agent that the model did not mean.
    ///
    /// Each key of ``agentKeys(ofOp:)`` is compared with case, `_` and `-`
    /// removed, as the resolver of the operations compares keys.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: The corrective, or `nil` when the call names at most one
    ///   agent, or its op does not take an agent.
    static func agentNameConflict(in arguments: GeneratedContent) -> AgentsToolRefusal? {
        guard case .structure(let properties, _) = arguments.kind,
            let op = explicitOp(of: properties) ?? inferredOp(of: arguments),
            let keys = agentKeys(ofOp: op)
        else {
            return nil
        }
        var names: [String] = []
        for name in keys.compactMap({ text(of: $0, in: properties) }) where !names.contains(name) {
            names.append(name)
        }
        guard names.count > 1, let field = keys.first else { return nil }
        return .invalid(AgentsToolText.conflictingAgentNames(names[0], names[1], field: field))
    }

    /// The ops whose `id` is the id of a run: `check agent`, `cancel agent`
    /// and `send agent`, as ``compactOps(ofVerbs:nouns:in:)`` gives them, and
    /// `check` alone, which no other operation has.
    private static let runIDOps = compactOps(
        ofVerbs: [CheckAgent.verb, CancelAgent.verb, SendAgent.verb], nouns: AgentsAliases.agent.allNouns
    ).union(compactOps(ofVerbs: [CheckAgent.verb], nouns: [""]))

    /// The keys that name an agent in a call on a run, and are not the `id`.
    private static let runAgentNameKeys = [AgentsAliases.nameParameter] + AgentsAliases.agentOnlyNames

    /// The keys of the `id` of a call on a run: `id` and its aliases in the
    /// table of the tool.
    private static let runIDKeys =
        [AgentsAliases.idParameter] + (AgentsAliases.toolNouns.first?.parameters[AgentsAliases.idParameter] ?? [])

    /// Gives the corrective for a call on a run whose agent name is not the
    /// agent of that run (``AgentsToolText/otherAgentOfRun(_:of:named:ids:)``).
    ///
    /// The resolver drops a key that is not a parameter, thus without this
    /// check `cancel agent` with the id of one run and the name of another
    /// agent would cancel a run that the model probably did not mean. The
    /// name of the agent, or its name to show, in any case, is accepted.
    ///
    /// - Parameter arguments: The payload of the model, after
    ///   ``resolvingOp(in:)``.
    /// - Returns: The corrective, or `nil` when the call is not a call on a run
    ///   of the caller, or it names no agent, or it names the agent of the run.
    private func runAgentMismatch(in arguments: GeneratedContent) async -> AgentsToolRefusal? {
        guard case .structure(let properties, _) = arguments.kind,
            let op = Self.explicitOp(of: properties), Self.runIDOps.contains(Self.compactOp(op)),
            let id = Self.runIDKeys.lazy.compactMap({ Self.text(of: $0, in: properties) }).first,
            let name = Self.runAgentNameKeys.lazy.compactMap({ Self.text(of: $0, in: properties) }).first
        else {
            return nil
        }
        let visibility = AgentRunVisibility.caller(ToolContext.current?.sessionID)
        guard let run = await context.visibleRun(named: id, to: visibility) else {
            return nil
        }
        let names = [run.agent.id, run.agent.displayName].map { $0.lowercased() }
        guard !names.contains(name.lowercased()) else {
            return nil
        }
        let ids = await context.visibleRuns(to: visibility).map(\.id.description)
        return .invalid(AgentsToolText.otherAgentOfRun(id, of: run.agent.id, named: name, ids: ids))
    }

    /// Gives the text of a key of a payload, with white space removed, or
    /// `nil` when the key has no text. Keys compare with case, `_` and `-`
    /// removed (``normalizedKey(_:)``).
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - properties: The fields of the payload.
    /// - Returns: The text.
    private static func text(of key: String, in properties: [String: GeneratedContent]) -> String? {
        let wanted = normalizedKey(key)
        guard case .string(let value)? = properties.first(where: { normalizedKey($0.key) == wanted })?.value.kind
        else { return nil }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// The keys of `start agent`: its fields and the aliases of its agent
    /// field, normalized (``normalizedKey(_:)``).
    private static let startAgentKeys = Set(
        (AgentsAliases.agentNames + ["prompt", "workingDirectory"]).map(normalizedKey))

    /// Gives the op of a payload with no `op` whose fields fit one op alone:
    /// `start agent` for a `prompt` and an agent name, with no field that
    /// `start agent` does not take. Seen live in the bench run planner24:
    /// `{"name": "planner", "agent": "planner", "prompt": "…"}`.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: `start agent`, or `nil` when the payload holds an op or
    ///   its fields do not fit `start agent` alone. The resolver then gives
    ///   the corrective of an unknown op.
    static func inferredOp(of arguments: GeneratedContent) -> String? {
        guard case .structure(let properties, _) = arguments.kind, explicitOp(of: properties) == nil else {
            return nil
        }
        let keys = Set(properties.keys.map(normalizedKey))
        guard keys.isSubset(of: startAgentKeys), keys.contains(normalizedKey("prompt")),
            !keys.isDisjoint(with: AgentsAliases.agentNames.map(normalizedKey))
        else {
            return nil
        }
        return StartAgent.opString
    }

    /// The op that the hook of the resolver proposes when
    /// ``inferredOp(of:)`` gives none. It names no operation, thus the
    /// resolver gives the corrective of an unknown op.
    static let noProposedOp = ""

    /// The inference hook of the resolver of the tool.
    ///
    /// It gives ``inferredOp(of:)``, or ``noProposedOp`` when that gives
    /// none. The hook never gives `nil`, because a `nil` lets the resolver
    /// infer an op from the keys of the payload alone. That inference can
    /// choose an op that writes: `{"name": "reviewer"}` fits
    /// `trash agent`. A call with no op must not trash an agent, thus the
    /// tool infers only `start agent`.
    ///
    /// - Parameter arguments: The payload of the model, with no `op`.
    /// - Returns: The op that the resolver matches.
    static func resolverProposal(of arguments: GeneratedContent) -> String? {
        inferredOp(of: arguments) ?? noProposedOp
    }

    /// The `op` of a payload, or `nil` when it has none or an empty one.
    ///
    /// - Parameter properties: The fields of the payload.
    /// - Returns: The op.
    static func explicitOp(of properties: [String: GeneratedContent]) -> String? {
        guard case .string(let op)? = properties[OperationKeys.opFieldName]?.kind,
            !op.trimmingCharacters(in: .whitespaces).isEmpty
        else {
            return nil
        }
        return op
    }

    /// A key with case, `_` and `-` removed.
    ///
    /// - Parameter key: The key.
    /// - Returns: The normalized key.
    static func normalizedKey(_ key: String) -> String {
        key.lowercased().filter { $0 != "_" && $0 != "-" }
    }
}

extension AgentsTool: BackgroundTool {
    /// The mount of one call: the mount that the called operation declares
    /// on its `@Operation`.
    ///
    /// `start agent` is background, with no timeout, because a run can take
    /// any time. `list agents`, `show agent`, `search agents`, `check agent`,
    /// `cancel agent`, `add agent`, `edit agent`, `trash agent`,
    /// `restore agent`, `empty trash`, `enable agent`, `disable agent`,
    /// `list diagnostics`,
    /// `send agent`, `send caller`, and an op that names no operation are synchronous.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: The mount of the operation that `arguments` names.
    public func mount(for arguments: GeneratedContent) -> ToolMount? {
        operationTool.mount(for: Self.resolvingOp(in: arguments))
    }

    /// Gives the short description that the pending text names a background
    /// call by: `agent <name>: <start of the prompt>` for `start agent`, the
    /// one background operation.
    ///
    /// The `next` text of the pending envelope is the default of
    /// FoundationModelsExtras
    /// (`PendingRunEnvelope.defaultCollectInstruction(forCompletionToken:describing:)`).
    /// It names this description and the completion token, the same token
    /// that the mail of the final message names the run by. That package
    /// owns the one copy of the text.
    ///
    /// The description keeps the first line of the prompt that holds text,
    /// cut to `AgentsToolText.callDescriptionTextLimit` characters with
    /// `…`, as the background calls of the Multitool package do.
    ///
    /// - Parameter arguments: The payload of the model.
    /// - Returns: The description of a `start agent` call with a name, or
    ///   `nil` for each other call, which is then named by its op.
    public func callDescription(for arguments: GeneratedContent) -> String? {
        guard mount(for: arguments)?.mode == .background,
            let name = AgentsAliases.agentNames.lazy.compactMap({ Self.string($0, of: arguments) }).first
        else {
            return nil
        }
        return AgentsToolText.callDescription(agent: name, prompt: Self.string("prompt", of: arguments) ?? "")
    }

    /// The string field `field` of `arguments`, or `nil`. The key is compared
    /// with case, `_` and `-` removed, as the resolver of the operations
    /// compares keys. A key that is equal to `field` comes first.
    ///
    /// - Parameters:
    ///   - field: The name of the field.
    ///   - arguments: The payload of the model.
    /// - Returns: The value, when it is a string.
    private static func string(_ field: String, of arguments: GeneratedContent) -> String? {
        guard case .structure(let properties, _) = arguments.kind else {
            return nil
        }
        let property =
            properties[field] ?? properties.first { key, _ in normalizedKey(key) == normalizedKey(field) }?.value
        guard case .string(let value)? = property?.kind else {
            return nil
        }
        return value
    }

    /// Gives the canceler of the call `completionToken`: it cancels the run
    /// that the call started, or the run that the call starts later.
    ///
    /// When the call has a run, the canceler waits until the body of the call
    /// settled the call with its own terminal event, which holds the final
    /// message of the run ("… was cancelled."). The sweep of the run plane
    /// (`cancelAll()`, `close()`) runs the canceler and then keeps that
    /// terminal event. Without the wait, the sweep gives the call a terminal
    /// event with no final message. The sweep runs in the background, thus
    /// this wait does not delay `cancelAll()`. A call with no run yet has no
    /// body to wait for: the canceler returns at once.
    ///
    /// The Router asks for the canceler of each background call before the
    /// body of the call runs. Thus this call also opens the call in the record of the
    /// started runs: from now on, `check agent`, `cancel agent`, and
    /// `send agent` wait for the body to add its run, and do not answer that
    /// no run has the token.
    ///
    /// - Parameter completionToken: The completion token of the call.
    /// - Returns: The canceler. It reports `OperationOutcome.cancelled`.
    public func canceler(
        forCompletionToken completionToken: String
    ) -> (@Sendable () async -> OperationOutcome)? {
        let startedRuns = context.startedRuns
        startedRuns.open(call: completionToken)
        return {
            if let call = startedRuns.cancelRun(ofCall: completionToken) {
                _ = await call.wait(completionToken: completionToken, seconds: nil)
            }
            return .cancelled
        }
    }
}

extension AgentsTool {
    /// Stops the tasks that follow the reloads of the registry for the tool,
    /// and waits until they end. A host calls it when it closes the session of
    /// the tool. When the call returns, those tasks hold nothing of the
    /// session: a release of the tool then releases its context and its
    /// runner, if the host holds them no more.
    ///
    /// The call stops two tasks:
    ///
    /// - The task of the catalog notices of the tool. The
    ///   ``catalogNoticeBoard`` then gets no later notice.
    /// - The task of the agent search of the runner, which starts the embed of
    ///   a new catalog at each reload. Each tool over the runner uses this one
    ///   search. A later search still reads the current catalog.
    ///
    /// The call does not stop a run, and the tool still does each operation. A
    /// second call does nothing. A release of the tool with no call also
    /// releases the context and the runner, but the tasks then end later.
    ///
    /// The wait also ends on a cancel of the caller: a task that a cancel does
    /// not end does not hold a host that quits or closes a session.
    public func stopFollowing() async {
        await notices.stop()
        await context.runner.agentSearch.stop()
    }
}

extension AgentsTool: CatalogNoticing {
    /// The board that each session that mounts the tool joins. A reload that
    /// changes the agents that the tool can start posts one notice on it.
    public var catalogNoticeBoard: CatalogNoticeBoard {
        notices.board
    }
}

extension AgentsTool: AgentLaunching {
    /// The agents that the tool can start now, read from the current catalog
    /// of the registry, thus a reload shows. The grant of the tool selects
    /// them (`AgentsToolContext.canStart(_:)`): the allowed names, if any,
    /// and not the agent of the run. A tool with only the message operations
    /// starts none, and gives an empty list.
    ///
    /// - Returns: One entry for each agent, in catalog order, with its
    ///   description on one line.
    public func launchableAgents() async -> [CatalogEntry] {
        switch context.grant {
        case .full:
            AgentCatalogNotices.entries(of: context.startableAgents())
        case .messagingOnly:
            []
        }
    }
}

extension AgentsTool: GraphQLEndpointTool {
    /// One endpoint: the `agents` endpoint (``AgentsGraph``) over the
    /// registry of `context.runner`, for each grant.
    ///
    /// Each read gives the same instance, and so does each other tool over
    /// the same registry: the registry made it one time. The endpoint reads
    /// the current catalog of the registry, thus a reload shows in it and in
    /// `list agents`.
    public var graphQLEndpoints: [any GraphQLEndpoint] {
        [endpoint]
    }
}

/// The first step of a call of the `agents` tool (``AgentsTool/callStep(of:)``).
enum AgentsCallStep {
    /// The payload alone causes this refusal. The call runs no operation.
    case corrective(AgentsToolRefusal)

    /// The payload with the op of ``AgentsTool/resolvingOp(in:)``, for the
    /// resolver of the operations.
    case resolved(GeneratedContent)
}

/// The result of a call of the `agents` tool
/// (``AgentsTool/answer(to:through:)``).
enum AgentsCallAnswer {
    /// The refusal of the tool. The call ran no operation.
    case corrective(AgentsToolRefusal)

    /// The plain-text answer of the operation.
    case answer(String)
}
