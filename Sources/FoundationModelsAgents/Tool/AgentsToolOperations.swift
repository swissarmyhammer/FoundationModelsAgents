import Foundation
import FoundationModels
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Operations

/// The answers of the operations of the `agents` tool.
///
/// Each answer is plain text: `.success` or `.corrective(String)`. A
/// correction is a text result in the same turn, never a thrown error, and
/// never a post. `AgentsTool` decodes the JSON string that `OperationTool`
/// makes of the answer, thus the model reads plain text.
typealias AgentsToolAnswer = CorrectiveOutcome<String>

/// Lists the agents that the model can start, and the agents that are off
/// (`list agents`).
@Generable
@Operation(
    verb: "list", noun: "agents",
    description: "List each agent, with its description. An agent with enabled: false is off and cannot start.",
    isReadOnly: true)
struct ListAgents {
    /// The query that each agent of the list must pass, or `nil` for each
    /// agent.
    @Guide(description: ListAgents.filterGuide)
    var filter: String?

    /// The most agents of the page, or `nil` for `ListPaging.defaultSize`.
    /// `first`, the name of the endpoint, is an alias in the table of the
    /// noun.
    @Guide(description: AgentsToolGuides.limit)
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page. `after`,
    /// the name of the endpoint, is an alias in the table of the noun.
    @Guide(description: AgentsToolGuides.cursor)
    var cursor: String?
}

extension ListAgents {
    /// The guide of `filter`: the query syntax of the metadata registry, and
    /// the rule of plain words in a list.
    static let filterGuide = SearchQuery.syntaxSummary
        + " The list has only the agents that have each word."

    /// Gives one page of the agents that the tool can start: one
    /// `- name: description` line for each agent, the cursor of the next page
    /// while more agents follow, then the delegation sentence. An agent that
    /// is off has a `- name (enabled: false): description` line. With a
    /// `filter` that holds text, the list has only the agents that pass it. A
    /// blank `filter` is the same as no `filter`, because the parameter is
    /// optional. The page is the page of the `agents` query of the endpoint,
    /// with the same cursor.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The answer of
    ///   ``AgentsToolContext/listAnswer(filter:request:)``, or the corrective
    ///   of a `limit` below one or a text that is not a cursor.
    /// - Throws: A cancellation, or the error of the token counter.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await AgentsToolPage.answer(limit: limit, cursor: cursor) { request in
            try await context.listAnswer(
                filter: filter.flatMap { AgentDefinitionRules.holdsText($0) ? $0 : nil }, request: request)
        }
    }
}

/// Shows one agent of the catalog (`show agent`, D251).
@Generable
@Operation(
    verb: "show", noun: "agent",
    description: "Show one agent: its settings, its file, its diagnostics and its full instructions.",
    isReadOnly: true)
struct ShowAgent {
    /// The id of the agent. `name` is an alias, because the operation has no
    /// display name. The other aliases are those of the `id` of
    /// ``AgentsAliases/agent``.
    ///
    /// The schema of the tool has one `id` field with the guide of the first
    /// operation that declares it. Thus this guide names each use of the
    /// field.
    @Guide(description: AgentsToolGuides.id)
    @OperationParam(aliases: ["name"])
    var id: String
}

extension ShowAgent {
    /// Gives the fields of the agent with the id ``id``, as the `agent(id:)`
    /// query of the `agents` endpoint (``AgentsGraph``) reads them.
    ///
    /// The operation reads the catalog, thus the agents that the tool can
    /// start do not limit it. It also gives an agent that is off, the default
    /// agent, and the agent of the run that holds the tool.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The fields, or the `NOT_FOUND` corrective with the ids of
    ///   the catalog when no agent has the id.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        let catalog = context.runner.registry.catalog()
        guard let definition = catalog.definition(named: id) else {
            return .corrective(AgentsToolText.agentNotFound(id, ids: catalog.definitions.map(\.id)))
        }
        return .success(AgentsToolText.details(of: definition, in: catalog))
    }
}

/// Lists the diagnostics of the catalog (`list diagnostics`, D251).
@Generable
@Operation(
    verb: "list", noun: "diagnostics",
    description: "List each problem of the agent files, with its severity, its agent and its file. You get one page, and the cursor of the next page.",
    isReadOnly: true)
struct ListDiagnostics {
    /// The most diagnostics of the page, or `nil` for
    /// `ListPaging.defaultSize`. `first`, the name of the endpoint, is an
    /// alias.
    @Guide(description: AgentsToolGuides.limit)
    @OperationParam(aliases: ["first"])
    var limit: Int?

    /// The cursor of the page before, or `nil` for the first page. `after`,
    /// the name of the endpoint, is an alias.
    @Guide(description: AgentsToolGuides.cursor)
    @OperationParam(aliases: ["after"])
    var cursor: String?
}

extension ListDiagnostics {
    /// Gives one page of the diagnostics of the catalog, also of a file that
    /// gave no agent: the findings that the `diagnostics` query of the
    /// `agents` endpoint (``AgentsGraph``) gives, cut into pages with the same
    /// cursor. The agents that the tool can start do not limit the list.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: One line for each diagnostic of the page, then the cursor of
    ///   the next page while more diagnostics follow, or "The catalog has no
    ///   diagnostics.". A `limit` below one or a text that is not a cursor
    ///   gives the corrective of the page error.
    /// - Throws: The error of the token counter of the host.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        let diagnostics = context.runner.registry.catalog().diagnostics.map(CatalogDiagnostic.init(_:))
        return try await AgentsToolPage.answer(limit: limit, cursor: cursor) { request in
            let page = try CatalogDiagnostic.page(of: diagnostics, request: request)
            return .success(try await AgentsToolText.diagnosticsPage(page, in: ToolContext.current?.modelTextBudget))
        }
    }
}

/// Finds the agents whose descriptions match a task (`find agents`, D61).
///
/// The search ranks the descriptions of the model-visible agents with
/// keywords and the embedding, then the selection model picks the best
/// matches (``AgentSearch``).
@Generable
@Operation(
    verb: "find", noun: "agents",
    description: "Find the agents whose descriptions match a task. You get the best matches first.",
    isReadOnly: true)
struct FindAgents {
    /// The task, or the kind of work, to find agents for. The metadata
    /// registry gives the guide.
    @Guide(description: SearchQuery.syntaxSummary)
    var query: String

    /// The most agents to give, or `nil` for `ListPaging.defaultSize`.
    @Guide(description: AgentsToolGuides.limit)
    var limit: Int?
}

extension FindAgents {
    /// Gives one `- name: description` line for each agent that the search
    /// finds for `query` and that the tool can start, best first, then the
    /// delegation sentence.
    ///
    /// The search covers only the agents that the tool can start now
    /// (``AgentsToolContext/startableAgents()``): not the agent of the run,
    /// only the names of `Agent(a, b)`, and no agent that is off or that the
    /// model cannot see.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The answer of
    ///   ``AgentsToolContext/searchAnswer(query:limit:cursor:among:)``.
    /// - Throws: The error of the search.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await context.searchAnswer(query: query, limit: limit, cursor: nil, among: context.startableAgents)
    }
}

/// Starts an agent on a task (`start agent`).
///
/// The one background operation of the tool: in a Router session each call
/// waits for its run up to the settle period of the session. A run that ends
/// in that time gives its final message as the answer. A run that continues
/// gives the pending envelope, and its final message comes later as mail. The other operations keep the default
/// synchronous mount and answer in band.
@Generable
@Operation(
    verb: "start", noun: "agent",
    description: "Start an agent on a task. A run that ends fast gives its final message; a longer run works in the background.",
    mount: ToolMount(mode: .background))
struct StartAgent {
    /// The name of the agent to start. The other names are those of the
    /// agent field of `schedule agent` and of other agent tools, thus a model
    /// that mixes them still starts the agent (``AgentsAliases/agentNames``).
    ///
    /// The fused schema has one `name` field, and this operation declares it
    /// first. Thus the guide also tells the use in `add agent` and
    /// `edit agent`.
    @Guide(description: AgentsToolGuides.name)
    @OperationParam(aliases: ["agent", "agentName", "agentId", "agentID", "agentType", "subagent", "subagentType"])
    var name: String

    /// The full task for the agent.
    @Guide(description: AgentsToolGuides.prompt)
    var prompt: String

    /// The working folder of the run, or `nil` for the folder of the creator
    /// of the run (``AgentsToolContext/requestedDirectory(at:)``).
    @Guide(
        description: """
            Optional. Omit the field to have the agent work in your own folder. \
            When given, the path of an existing folder for the agent to work in, never the text nil. \
            A relative path starts from your working folder.
            """)
    var workingDirectory: String?
}

extension StartAgent {
    /// Starts the agent `name` with `prompt`.
    ///
    /// The run gets `ToolContext.current`, the context of this call. In a
    /// Router session this call is the background body of the call: it waits
    /// for the run, and gives the final message text of the run as its
    /// answer (``AgentsToolContext/finalMessage(of:startedBy:)``). When the
    /// run ends in the settle period of the session, the model gets this
    /// answer. Else the Router answers the model with the pending envelope,
    /// and delivers the final message later as mail. Outside a Router
    /// session there is no context: the call returns at once with the id of
    /// the run, and the model uses `check agent`.
    ///
    /// The call reads the catalog again, thus after a reload a changed agent
    /// runs with its new definition, and a removed agent gives a corrective.
    ///
    /// The new run gets the depth of the calling run plus one, and the slot
    /// of the calling run for `model: inherit`. A session that is not a run
    /// gives depth one and ``AgentEnvironment/defaultSlot``. Above
    /// ``AgentEnvironment/maxDepth`` the call starts no run. The new run gets
    /// the full `agents` tool of its own only when its `tools` key has an
    /// explicit `Agent`, `Agent(a, b)`, or `agents` entry and it is below
    /// `maxDepth`. Else it gets the messaging tool, unless its
    /// `disallowedTools` key denies the `agents` tool.
    ///
    /// The new run works in the folder of `workingDirectory` when the call
    /// names one (``AgentsToolContext/requestedDirectory(at:)``). Else it
    /// works in the folder of its creator, the session of this call: a child
    /// of a run works in the folder of the calling run, and a run that a
    /// session starts, and the session is not a run, works in
    /// ``AgentEnvironment/workingDirectory``
    /// (``AgentRunRequest/workingDirectory(default:)``). The run never works
    /// in the folder of its agent by default. A named folder that does not
    /// exist starts no run.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The final message text of the run in a Router session, or
    ///   the id of the run outside one. The report of a run whose setup
    ///   failed. A corrective for a blank prompt, for a name that the tool
    ///   cannot start, for a name that no agent has, for a depth above the
    ///   limit, for a folder that does not exist, or for a runner that
    ///   ``AgentRunner/stop()`` stopped.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        guard AgentDefinitionRules.holdsText(prompt) else {
            return .corrective(AgentsToolText.blankPrompt)
        }
        let startable = context.startableAgents()
        guard let definition = startable.first(where: { $0.id == name }) else {
            return .corrective(unavailableText(startable: startable.map(\.id), in: context))
        }
        let runner = context.runner
        let maxDepth = runner.environment.maxDepth
        guard context.childDepth <= maxDepth else {
            return .corrective(AgentsToolText.atDepthLimit(maxDepth: maxDepth))
        }
        let requestedDirectory = context.requestedDirectory(at: workingDirectory)
        if let requestedDirectory, !Self.isFolder(requestedDirectory) {
            return .corrective(AgentsToolText.missingFolder(requestedDirectory))
        }
        let callContext = ToolContext.current
        let started = await runner.startUnlessStopped(
            AgentRunRequest(
                definition: definition, prompt: prompt, context: callContext,
                inheritedSlot: context.inheritedSlot, depth: context.childDepth, parent: context.parent,
                agentsTool: AgentRun.agentsTool(of: runner), questionTarget: SubagentQuestionTarget.current,
                requestedDirectory: requestedDirectory))
        guard let run = started else {
            return .corrective(AgentsToolText.stopped)
        }
        guard !run.isSetupFailure else {
            return .success(run.report)
        }
        guard let callContext else {
            return .success(AgentsToolText.started(run))
        }
        return .success(await context.finalMessage(of: run, startedBy: callContext))
    }

    /// Tells whether `url` is a folder that exists.
    ///
    /// The stack of Extras reads the file system: a one-layer stack whose
    /// root is `url` holds its root only when that root is a folder.
    ///
    /// - Parameter url: The folder that `workingDirectory` names.
    /// - Returns: `true` when the file system has a folder at `url`.
    private static func isFolder(_ url: URL) -> Bool {
        !DotfolderStack(layers: [DotfolderStack.Layer(source: .project, root: url)]).layerDirectories().isEmpty
    }

    /// Gives the corrective for a name that the tool cannot start.
    ///
    /// - Parameters:
    ///   - startable: The names of the agents that the tool can start now.
    ///   - context: The shared context of the tool.
    /// - Returns: The own-agent corrective when `name` is the agent of the
    ///   run that holds the tool. The disabled corrective when the agent is
    ///   off. The not-permitted corrective when the
    ///   catalog has a model-visible agent `name` that `Agent(a, b)` does not
    ///   permit. Otherwise the unknown-agent corrective.
    private func unavailableText(startable: [String], in context: AgentsToolContext) -> String {
        guard !context.isOwnAgent(name) else {
            return AgentsToolText.ownAgent(name, available: startable)
        }
        if let corrective = context.disabledCorrective(forAgent: name, startable: startable) {
            return corrective
        }
        let isVisible = context.runner.registry.catalog().definition(named: name)?.isModelVisible == true
        return isVisible
            ? AgentsToolText.notPermitted(name, available: startable)
            : AgentsToolText.unknownAgent(name, available: startable)
    }
}

/// Gives the state of a run (`check agent`).
@Generable
@Operation(verb: "check", noun: "agent", description: "Get the state of a run. The call never waits.")
struct CheckAgent {
    /// The id of the run, or `nil` for each run of the caller.
    @Guide(description: AgentsToolGuides.id)
    var id: String?
}

extension CheckAgent {
    /// Gives the state of the run `id` at once, or of each run of the caller
    /// when there is no `id`. The call never waits for a run to end. It
    /// waits only for a `start agent` call of the pass before whose body did
    /// not add its run yet, thus it finds the run of that call.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The report of the run (``AgentRun/checkReport(by:)``):
    ///   still working with the shared pending-work instruction, its
    ///   progress and, after its task turn, the count of open runs that it
    ///   started, with ``AgentRun/unchangedCheckSentence`` first when
    ///   nothing changed after the last check of the caller; finished with
    ///   the full text; failed with the reason; or cancelled.
    ///   With no `id`, one report for each run of the caller. A corrective
    ///   for an id that no run of the caller has.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        guard let id else {
            return await context.reportsOfCallerRuns()
        }
        return await context.answer(forRun: id) { run in
            .success(run.checkReport(by: ToolContext.current?.sessionID))
        }
    }
}

/// Cancels a run (`cancel agent`).
@Generable
@Operation(verb: "cancel", noun: "agent", description: "Stop a run and the runs that it started, before their work is done.")
struct CancelAgent {
    /// The id of the run to cancel.
    @Guide(description: AgentsToolGuides.id)
    var id: String
}

extension CancelAgent {
    /// Cancels the run `id`, and gives the `CancelOutcome` as text.
    ///
    /// When `id` is the token of a `start agent` call whose body did not add
    /// its run yet, the call first waits for that body, thus it cancels the
    /// run of that call.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The text of the `CancelOutcome`, or a corrective for an id
    ///   that no run of the caller has.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.answer(forRun: id) { run in
            .success(AgentsToolText.cancel(run.requestCancel(), of: run))
        }
    }
}

/// Sends a message to a run that the caller started (`send agent`).
@Generable
@Operation(
    verb: "send", noun: "agent",
    description: "Send a message to a run that you started. The run answers it before it ends.")
struct SendAgent {
    /// The id of the run that gets the message.
    @Guide(description: AgentsToolGuides.id)
    var id: String

    /// The text of the message.
    @Guide(description: AgentsToolGuides.message)
    var message: String
}

extension SendAgent {
    /// Sends `message` to the run `id` of the caller
    /// (``AgentRun/deliver(_:from:)``).
    ///
    /// The id is the id of the run, or the completion token of the
    /// `start agent` call that started it. When that call did not add its
    /// run yet, the call first waits for it, the same as `check agent`. A
    /// run that accepts the message answers it before it ends, and its final
    /// message comes to the caller as mail.
    ///
    /// When `id` is the id of the session that started the run of this
    /// tool, the call does the same as `send caller`
    /// (``AgentsToolContext/messageCaller(_:from:)``). A run id is the id of its
    /// session, thus the id of the parent run names the caller.
    ///
    /// Each message that goes to a run, or that a run refuses because it
    /// ended, gives one `agent.message.sent` record with the `to_run`
    /// direction. A message to the caller gives the `to_caller` record of
    /// `send caller`. A blank message and an unknown id send nothing and give
    /// no record.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The sent text when the run or the caller accepted the
    ///   message. A corrective for a blank message, for the id of the run
    ///   that holds the tool (``AgentsToolContext/isOwnRun(_:)``), for a run
    ///   that ended, or for an id that names no run of the caller and not the
    ///   caller.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        if let corrective = AgentsToolContext.blankMessageCorrective(message) {
            return corrective
        }
        guard !context.isCaller(id) else {
            return await context.messageCaller(message)
        }
        guard !context.isOwnRun(id) else {
            return .corrective(AgentsToolText.ownRun(id))
        }
        return try await context.answer(forRun: id) { run in try deliver(to: run, in: context) }
    }

    /// Gives `message` to `run`, and records the message: one
    /// `agent.message.sent` log record and span event with the `to_run`
    /// direction (``AgentsToolContext/record(_:)``).
    ///
    /// The sender is the session of the call (`MailSender.session(_:)` with
    /// the `sessionID` of `ToolContext.current`). A call that has no
    /// `ToolContext`, for example a call of the tool outside a Router
    /// session, sends as `MailSender.user`.
    ///
    /// - Parameters:
    ///   - run: A run of the caller.
    ///   - context: The shared context of the tool.
    /// - Returns: The sent text when the run accepted the message, or the
    ///   corrective for a run that ended.
    /// - Throws: Never in practice: ``AgentRun/deliver(_:from:)`` throws only
    ///   for a sender that is not a session and not a user.
    private func deliver(to run: AgentRun, in context: AgentsToolContext) throws -> AgentsToolAnswer {
        let sender: MailSender = ToolContext.current.map { .session($0.sessionID) } ?? .user
        let outcome = try run.deliver(message, from: sender)
        context.record(
            AgentMessageRecord(
                direction: .toRun, run: run, outcome: AgentsTelemetry.MessageOutcome(outcome), length: message.count))
        switch outcome {
        case .delivered(let mailID):
            AgentMessageSent.attach(
                mailID: mailID, direction: .toChild, receiverRunID: run.id, receiverSession: run.id,
                logger: context.runner.environment.makeRunLogger())
            return .success(AgentsToolText.messageSent(to: run))
        case .ended(let state):
            return .corrective(AgentsToolText.runEnded(id: run.id.description, state: state))
        }
    }
}

/// Sends a message to the session that started the run (`send caller`).
///
/// The noun alias `parent` gives this operation, thus `send parent` is the
/// same call.
@Generable
@Operation(
    verb: "send", noun: "caller",
    description: """
        Send a message to the session that started you, while you go on working. \
        When your work is done, your last message goes to it as your result.
        """)
struct SendCaller {
    /// The text of the message.
    @Guide(description: AgentsToolGuides.message)
    var message: String
}

extension SendCaller {
    /// Sends `message` to the caller of the run
    /// (``AgentsToolContext/messageCaller(_:from:)``). The caller gets it as
    /// mail, and the run continues. `messageCaller(_:from:)` writes the one
    /// `agent.message.sent` record of the call, with the `to_caller`
    /// direction, because `send agent` with the id of the caller uses it too.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The sent text. A corrective for a run with no caller, or
    ///   for a blank message.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        await context.messageCaller(message)
    }
}
