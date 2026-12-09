import Foundation
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Operations
import ULID

/// The plain-text answers of the `agents` tool.
///
/// Each answer is text for the model. A corrective text tells the model what
/// was wrong and what it can do now, in the same turn.
enum AgentsToolText {
    /// The answer of `list agents` when no agent matches, and the end of a
    /// corrective when the tool can start no agent.
    static let noAgents = "No agents are available."

    /// The corrective of `show agent` of the `agents` tool and of
    /// `show schedule` and `start schedule` of the `schedules` tool for a
    /// blank `id`: the `toolAnswer` of the missing `id` of Extras. A blank
    /// `id` is a given `id`, thus the shared tool does not give the first
    /// page of the list for it.
    static let blankID = OperationError.missingRequired([AgentsAliases.idParameter]).toolAnswer

    /// Gives the corrective of `show agent`, and of `show schedule` and
    /// `start schedule` of the `schedules` tool, for an id that holds no text: the one rule of a blank `id` of a show.
    ///
    /// - Parameter id: The id that the model gave.
    /// - Returns: ``blankID`` as a corrective for a blank id, or `nil` for an
    ///   id that holds text.
    static func blankIDCorrective(_ id: String) -> AgentsToolAnswer? {
        AgentDefinitionRules.holdsText(id) ? nil : .corrective(blankID)
    }

    /// The answer of a search that finds no agent.
    static let noMatchingAgents = "No agent matches this search. Do the task yourself."

    /// Gives the answer of a search that finds no agent.
    ///
    /// - Parameter unknownKeys: The keys of the query that no agent has.
    /// - Returns: ``noMatchingAgents``, and a line with the keys when there
    ///   are some.
    static func noMatchingAgents(unknownKeys: [String]) -> String {
        naming(unknownKeys, noun: "agent", after: noMatchingAgents)
    }

    /// Gives the answer of a list or a search with no match, with the keys of
    /// the query that no item has.
    ///
    /// - Parameters:
    ///   - unknownKeys: The keys of the query that no item has.
    ///   - noun: The noun of an item, for example `agent`.
    ///   - text: The sentence that tells that no item matches.
    /// - Returns: `text`, and a line with the keys when there are some.
    static func naming(_ unknownKeys: [String], noun: String, after text: String) -> String {
        guard !unknownKeys.isEmpty else { return text }
        return text + "\nNo \(noun) has these keys of the query: " + unknownKeys.joined(separator: listSeparator) + "."
    }

    /// Gives the text of one page of a search, with no cut.
    ///
    /// - Parameters:
    ///   - agents: The agents of the page. It is not empty.
    ///   - next: The cursor of the next page, or `nil` on the last page.
    /// - Returns: The line of each agent, the cursor, and the delegation
    ///   sentence.
    static func searchPage(_ agents: [AgentDefinition], next: SearchCursor?) -> String {
        agentLines(agents) + searchPageEnd(next: next)
    }

    /// Gives one `- name: description` line for each agent.
    ///
    /// - Parameter agents: The agents, in answer order.
    /// - Returns: The lines.
    private static func agentLines(_ agents: [AgentDefinition]) -> String {
        AgentsToolDescription.lines(for: agents.map(AgentsToolDescription.Entry.init))
    }

    /// Gives the text of one page of a search. Lines that do not fit the
    /// budget have a cut with a mark. The cursor and the delegation sentence
    /// are always complete.
    ///
    /// - Parameters:
    ///   - agents: The agents of the page. It is not empty.
    ///   - next: The cursor of the next page, or `nil` on the last page.
    ///   - budget: The text budget of the call, or `nil` for no limit.
    /// - Returns: The text.
    /// - Throws: The error of the token counter of the host.
    static func searchPage(
        _ agents: [AgentDefinition], next: SearchCursor?, in budget: ModelTextBudget?
    ) async throws -> String {
        let end = searchPageEnd(next: next)
        let fitted = try await ModelText.fitted(agentLines(agents), beside: end, in: budget) { _ in
            "Call search agents with a smaller limit to read the rest in pages."
        }
        return fitted.text + end
    }

    /// The end of a page of `search agents`.
    private static let searchPages = AgentsToolPage(
        op: SearchAgents.opString, moreSentence: "More agents match.", sameParameters: ["query"])

    /// Gives the text after the lines of a page of a search: the cursor of the
    /// next page, and the delegation sentence.
    ///
    /// - Parameter next: The cursor of the next page, or `nil`.
    /// - Returns: The text.
    private static func searchPageEnd(next: SearchCursor?) -> String {
        agentsPageEnd(nextPage: next.map { cursor in searchPages.nextPage(after: "\(cursor)") })
    }

    /// Gives the text after the lines of a page of agents: the cursor of the
    /// next page, and the delegation sentence.
    ///
    /// - Parameter nextPage: The text of the next page
    ///   (``AgentsToolPage/nextPage(after:)``), or `nil` on the last page.
    /// - Returns: The text.
    private static func agentsPageEnd(nextPage: String?) -> String {
        blockSeparator
            + [nextPage, AgentsToolDescription.delegationSentence].compactMap(\.self).joined(separator: blockSeparator)
    }

    /// The sentence after the cursor of a page of `list agents`.
    static let moreAgents = "More agents follow."

    /// The sentence for an agent whose line alone does not fit the room of
    /// one result: the text of the line is cut.
    static let readingCutAgent = "The line of this agent is cut. Call show agent with its id to read it in full."

    /// Gives the answer of `list agents` for one page: one
    /// `- name: description` line for each agent, the cursor of the next page
    /// while more agents follow, then the delegation sentence. A page that
    /// does not fit the room of one result gives fewer lines, and its cursor
    /// names the last line that stays (`Page.fitted(in:render:readingItem:)`
    /// of Extras).
    ///
    /// - Parameters:
    ///   - page: The page of the agents.
    ///   - pages: The end of each page of the list.
    ///   - budget: The text budget of the call, or `nil` for no limit.
    /// - Returns: The text, or ``AgentsToolPage/noMoreItems`` for an empty
    ///   page.
    /// - Throws: The error of the token counter of the host.
    static func agentsPage(
        _ page: Page<AgentSearchEntry>, pages: AgentsToolPage, in budget: ModelTextBudget?
    ) async throws -> String {
        guard !page.items.isEmpty else {
            return AgentsToolPage.noMoreItems
        }
        let fitted = try await page.fitted(
            in: budget, render: { entries in AgentsToolDescription.lines(for: entries.map(\.listEntry)) }
        ) { _ in
            readingCutAgent
        }
        let restore = page.items.contains { $0.trashed != nil } ? blockSeparator + restoreSentence : ""
        return fitted.text + restore + agentsPageEnd(nextPage: fitted.nextCursor.map(pages.nextPage(after:)))
    }

    /// The sentence after the lines of a page with a copy in the Trash.
    static let restoreSentence =
        "To put an agent back, use 'restore agent' with its id, and with its trash id when the Trash has more than "
        + "one copy of it. 'empty trash' deletes an agent in the Trash for good."

    /// The refusal of a search with a query that holds no text, with the code
    /// `INVALID_QUERY` of a search.
    static let blankQuery = AgentsToolRefusal(
        code: SearchQueryError.code,
        texts: TwoPartText(
            message: "There’s nothing to look for.",
            correction: "The query is blank. Put the task, or the kind of work, that you want an agent for in the "
                + "query."))

    /// The answer of `list diagnostics` for a catalog with no diagnostic.
    static let noDiagnostics = "The catalog has no diagnostics."

    /// Gives the answer of `list diagnostics`: one line for each diagnostic.
    ///
    /// - Parameter diagnostics: The diagnostics, in the order of the catalog.
    /// - Returns: The lines, each
    ///   ``- <SEVERITY> <CODE>: <message> (agent `<id>`, file `<path>`)``, or
    ///   ``noDiagnostics`` when there is none. The line of a diagnostic that
    ///   names no agent gives only the file.
    static func diagnosticsListing(of diagnostics: [AgentDiagnostic]) -> String {
        guard !diagnostics.isEmpty else {
            return noDiagnostics
        }
        return DiagnosticsListing.agents.lines(diagnostics.map(CatalogDiagnostic.init(_:)))
    }

    /// The words of one list of the diagnostics of a catalog noun: the noun
    /// of the `id` of a line, the end of a page, and the sentence of a cut
    /// line. `list diagnostics` of the `agents` tool and of the `schedules`
    /// tool give their pages in this one form.
    struct DiagnosticsListing: Sendable {
        /// The list of the diagnostics of the agents.
        static let agents = DiagnosticsListing(
            noun: AgentsAliases.agent.singular, op: ListDiagnostics.opString, showOp: ShowAgent.opString)

        /// The noun of the `id` of a diagnostic, for example `agent`.
        let noun: String

        /// The end of a page of the list.
        let pages: AgentsToolPage

        /// The sentence for a diagnostic that alone does not fit the room of
        /// one result: the text of the line is cut.
        let readingCut: String

        /// Makes the words of a list.
        ///
        /// - Parameters:
        ///   - noun: The noun of the `id` of a diagnostic.
        ///   - op: The op of the list, `list diagnostics`.
        ///   - showOp: The op that shows one item with its diagnostics.
        init(noun: String, op: String, showOp: String) {
            self.noun = noun
            pages = AgentsToolPage(op: op, moreSentence: "More diagnostics follow.")
            readingCut =
                "The line of this diagnostic is cut. Call \(showOp) with its \(noun) to read its diagnostics in full."
        }

        /// Gives one line for each diagnostic.
        ///
        /// - Parameter diagnostics: The diagnostics, in the order of the
        ///   catalog.
        /// - Returns: The lines, each
        ///   ``- <SEVERITY> <CODE>: <message> (<noun> `<id>`, file `<path>`)``.
        func lines(_ diagnostics: [CatalogDiagnostic]) -> String {
            diagnostics.map { diagnostic in
                let place = [
                    diagnostic.id.map { "\(noun) `\($0)`" },
                    diagnostic.path.map { "file `\($0)`" }
                ].compactMap(\.self).joined(separator: listSeparator)
                return "\(AgentsToolWriteText.line(of: diagnostic)) (\(place))"
            }.joined(separator: "\n")
        }
    }

    /// Gives the answer of `list diagnostics` for one page: one line for each
    /// diagnostic, then the cursor of the next page while more diagnostics
    /// follow. A page that does not fit the room of one result gives fewer
    /// lines, and its cursor names the last line that stays
    /// (`Page.fitted(in:render:readingItem:)` of Extras).
    ///
    /// - Parameters:
    ///   - page: The page of the diagnostics.
    ///   - listing: The words of the list. The default is the list of the
    ///     agents.
    ///   - budget: The text budget of the call, or `nil` for no limit.
    /// - Returns: The text, or ``noDiagnostics`` for an empty page.
    /// - Throws: The error of the token counter of the host.
    static func diagnosticsPage(
        _ page: Page<CatalogDiagnostic>, listing: DiagnosticsListing = .agents, in budget: ModelTextBudget?
    ) async throws -> String {
        guard !page.items.isEmpty else {
            return noDiagnostics
        }
        let fitted = try await page.fitted(in: budget, render: listing.lines) { _ in listing.readingCut }
        let end = fitted.nextCursor.map { cursor in blockSeparator + listing.pages.nextPage(after: cursor) }
        return fitted.text + (end ?? "")
    }

    /// Gives the answer of `show agent`: one `field: value` line for each
    /// field of the agent, with the field names of the catalog contract
    /// (D251).
    ///
    /// The body is last, because it is a text of many lines.
    ///
    /// - Parameters:
    ///   - definition: The agent.
    ///   - catalog: The catalog that holds the agent. It gives the
    ///     diagnostics of the agent.
    /// - Returns: The lines. An agent with no `description`, `model` or
    ///   `color` has no line for that field. The diagnostics are the lines of
    ///   ``diagnosticsListing(of:)``, or `none`. The body is as the file has
    ///   it, not rendered.
    static func details(of definition: AgentDefinition, in catalog: AgentCatalog) -> String {
        let diagnostics = catalog.diagnostics.filter { $0.agent == definition.id }
        let lines: [String?] = [
            "id: \(definition.id)",
            "name: \(definition.displayName)",
            definition.description.map { "description: \($0)" },
            definition.model.map { "model: \($0)" },
            definition.color.map { "color: \($0)" },
            "path: \(definition.url.path)",
            "layer: \(definition.layer.source) (root: \(definition.layer.root.path))",
            "enabled: \(definition.isEnabled)",
            diagnostics.isEmpty ? "diagnostics: none" : "diagnostics:\n\(diagnosticsListing(of: diagnostics))",
            "body:\n\(definition.body)"
        ]
        return lines.compactMap(\.self).joined(separator: "\n")
    }

    /// Gives the corrective of `show agent` with an id that no agent of the
    /// catalog has.
    ///
    /// - Parameters:
    ///   - id: The id that the model gave.
    ///   - ids: The id of each agent of the catalog.
    /// - Returns: The refusal, with the code `NOT_FOUND` of the catalog
    ///   contract. Its correction ends with the ids.
    static func agentNotFound(_ id: String, ids: [String]) -> AgentsToolRefusal {
        AgentsToolRefusal(
            code: ToolkitCode.notFound,
            texts: TwoPartText(
                message: "There’s no agent named “\(id)”.",
                correction: "No agent has the id \(id). "
                    + sentence(listing: ids, after: "The ids of the agents are:", whenEmpty: noAgents)))
    }

    /// The corrective of `start agent` with a prompt that holds no text.
    static let blankPrompt = TwoPartText(
        message: "The task for the agent is empty.",
        correction: "The prompt is blank. An agent sees only its prompt, so put the full task in the prompt.")

    /// The corrective of `start agent` with a `workingDirectory` whose folder
    /// does not exist.
    ///
    /// - Parameter folder: The folder that the field names, resolved against
    ///   the folder of the creator.
    /// - Returns: The two texts, with the path of `folder`.
    static func missingFolder(_ folder: URL) -> TwoPartText {
        TwoPartText(
            message: "The folder \(folder.path) doesn’t exist.",
            correction: "The folder \(folder.path) does not exist, so no agent started. Leave workingDirectory out to "
                + "use your own folder.")
    }

    /// The two texts of `start agent` after ``AgentRunner/stop()``. The
    /// person text is also the message of `RUNNER_NOT_AVAILABLE` of the
    /// endpoint.
    static let stopped = TwoPartText(
        message: "Agents can’t run right now.",
        correction: "The agent runner is stopped, and it starts no more agents. Do this part of the task yourself.")

    /// The error text of `agents agent start` before the first
    /// `AgentRegistry.load()`.
    static let catalogNotLoaded = """
        The agent catalog is not loaded. The host must call AgentRegistry.load() before it starts an agent.
        """

    /// The corrective of `send agent` and `send caller` with a message that
    /// holds no text.
    static let blankMessage = TwoPartText(
        message: "The message is empty.",
        correction: "The message is blank. Put the full text for the run in the message.")

    /// The two texts of `send caller` in a session that has no caller: a
    /// host session, or a run that a host started.
    static let noCaller = TwoPartText(
        message: "This message has no one to go to.",
        correction: "You have no caller, thus send caller sends nothing. Go on with your work: your final message is "
            + "your answer.")

    /// The mail that wakes a caller when the result of its restored child is already in its
    /// transcript as the result of the original call.
    static let claimedResultWake = "The result of your call to an agent is in the transcript."

    /// The first message of a restored run. The process stopped while the run
    /// worked, and the session reads its own transcript.
    static let restoredRunContinue = """
        The process stopped while you worked. Read your transcript, and go on with your task \
        from the last step.
        """

    /// The two texts of `send caller` when the mail to the caller did not go
    /// out: the session that started the run cannot get mail now.
    static let callerNotReachable = TwoPartText(
        message: "The message couldn’t be delivered.",
        correction: "The message was not sent: the session that started you cannot get mail now. Do not call "
            + "send caller again for this message. Go on with your work.")

    /// The answer of `send caller`, and of `send agent` with the id of the
    /// caller, when the message was sent to the caller.
    static let messageSentToCaller = """
        The message was sent to the session that started you. Go on with your work. \
        When your work is done, your last message goes to that session as your result.
        """

    /// The answer of `check agent` with no id for a caller with no run, and
    /// the end of the unknown-id corrective for such a caller.
    static let noRuns = "You have no runs."

    /// The start of each message that a caller sends to a run that it
    /// started. It tells the model of the run where the message came from.
    static let callerMessagePrefix = "Message from your caller:"

    /// Gives the prompt of a message that a caller sends to a run that it
    /// started.
    ///
    /// - Parameter message: The text of the caller.
    /// - Returns: ``callerMessagePrefix``, a space, and `message`.
    static func callerMessage(_ message: String) -> String {
        "\(callerMessagePrefix) \(message)"
    }

    /// The text between two names or two ids of a list.
    private static let listSeparator = ", "

    /// The text between two blocks of an answer: two run blocks of
    /// `check agent` with no id, or the agent lines and the delegation
    /// sentence of ``listing(of:)``.
    private static let blockSeparator = "\n\n"

    /// Gives the corrective of `start agent` when the new run would be deeper
    /// than ``AgentEnvironment/maxDepth``.
    ///
    /// - Parameter maxDepth: The depth limit.
    /// - Returns: The two texts. The correction tells what the model can do
    ///   now.
    static func atDepthLimit(maxDepth: Int) -> TwoPartText {
        TwoPartText(
            message: "Agents can’t be nested more than \(maxDepth) levels deep.",
            correction: "You cannot start an agent here: a run that you start would be more than \(maxDepth) levels "
                + "deep, and that is the limit. Do this part of the task yourself.")
    }

    /// Gives the answer of `check agent` with no id: one block for each run
    /// of the caller.
    ///
    /// - Parameters:
    ///   - runs: The runs of the caller, sorted by id.
    ///   - caller: The session id of the caller, or `nil` for a call outside
    ///     a Router session.
    /// - Returns: The ``AgentRun/checkReport(by:)`` of each run, with a blank
    ///   line between two reports, or ``noRuns`` when there is no run.
    static func reports(of runs: [AgentRun], caller: ULID?) -> String {
        guard !runs.isEmpty else {
            return noRuns
        }
        return runs.lazy.map { $0.checkReport(by: caller) }.joined(separator: blockSeparator)
    }

    /// Gives the answer of `start agent` outside a Router session, for a run
    /// in operation. No final message comes back to such a caller.
    ///
    /// - Parameter run: The run that the call started.
    /// - Returns: "Agent `name` started with the id `id`." and how to ask
    ///   about the run.
    static func started(_ run: AgentRun) -> String {
        "Agent \(run.agent.id) started with the id \(run.id). "
            + "Ask about it with {\"op\": \"check agent\", \"id\": \"\(run.id)\"}."
    }

    /// The most characters of the prompt that a call description keeps: the
    /// same limit as the background calls of the Multitool package.
    static let callDescriptionTextLimit = 60

    /// Gives the description of a `start agent` call that the pending text
    /// names the call by: `agent <name>: <start of the prompt>`.
    ///
    /// - Parameters:
    ///   - agent: The name of the agent of the call.
    ///   - prompt: The prompt of the call.
    /// - Returns: `agent <name>: ` and the first line of `prompt` that holds
    ///   text, cut to ``callDescriptionTextLimit`` characters with `…`, or
    ///   `agent <name>` when the prompt holds no text.
    static func callDescription(agent: String, prompt: String) -> String {
        let subject = "agent \(agent)"
        let line =
            prompt.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        guard !line.isEmpty else {
            return subject
        }
        let cut = line.count > callDescriptionTextLimit ? line.prefix(callDescriptionTextLimit) + "…" : Substring(line)
        return "\(subject): \(cut)"
    }

    /// Gives the corrective of an op on one agent with two different agents:
    /// for example one in `name` and one in `agent` or another agent key
    /// (``AgentsAliases/agentNames``).
    ///
    /// - Parameters:
    ///   - first: The first agent that the call names.
    ///   - second: The second agent that the call names.
    ///   - field: The field to give the agent in: `id` for an operation on one
    ///     agent of the catalog. The default is `name`.
    /// - Returns: The two texts.
    static func conflictingAgentNames(
        _ first: String, _ second: String, field: String = AgentsAliases.nameParameter
    ) -> TwoPartText {
        TwoPartText(
            message: "The request names two agents, “\(first)” and “\(second)”.",
            correction: "The call names two agents, \(first) and \(second). Give the agent one time, in the \(field) "
                + "field.")
    }

    /// The corrective of an op on a schedule that no schedule operation does
    /// (``onASchedule(op:)``).
    static let noScheduleOperations = "The agents tool has no schedule operations."

    /// Gives the corrective of an op with the noun `schedule`, and of
    /// `schedule agent`: each schedule operation is in GraphQL only, in the
    /// group `schedules`.
    ///
    /// The correction is the shared text of Extras for a GraphQL-only
    /// operation (`OperationError.graphQLOnlyOperation(opString:group:)`),
    /// the text that `OperationTool` gives for a call of such an operation.
    /// The message for a person names no operation.
    ///
    /// - Parameter op: The schedule operation that does the work of the call,
    ///   for example `add schedule`, or `nil` when no schedule operation does
    ///   it.
    /// - Returns: The two texts.
    static func onASchedule(op: String?) -> TwoPartText {
        TwoPartText(
            message: "Schedules aren’t managed with agents.",
            correction: op.map { op in
                OperationError.graphQLOnlyOperation(opString: op, group: GroupCorrection.schedules).description
            } ?? noScheduleOperations)
    }

    /// Gives the corrective of `start agent`, and of the agent of a session
    /// (``AgentCatalog/sessionAgent(named:)``), with a name that the catalog
    /// does not have, or that a reload removed.
    ///
    /// - Parameters:
    ///   - name: The name that the caller gave.
    ///   - available: The names of the agents that the caller can start now.
    /// - Returns: The two texts. The correction has the available names.
    static func unknownAgent(_ name: String, available: [String]) -> TwoPartText {
        TwoPartText(
            message: "There’s no agent named “\(name)”.",
            correction: "No agent has the name \(name). \(availability(available))")
    }

    /// Gives the corrective of `start agent`, and of the agent of a session
    /// (``AgentCatalog/sessionAgent(named:)``), with the name of an agent
    /// that is off. The text tells how to turn it on.
    ///
    /// - Parameters:
    ///   - name: The name that the caller gave.
    ///   - available: The names of the agents that the caller can start now.
    /// - Returns: The two texts. The correction has the available names.
    static func disabledAgent(_ name: String, available: [String]) -> TwoPartText {
        TwoPartText(
            message: "The agent “\(name)” is turned off.",
            correction: "The agent \(name) is off, and it cannot start. To switch it on, "
                + GroupCorrection.use(
                    "update(input: {id: \(GroupCorrection.quoted(name)), enabled: true})", in: GroupCorrection.agents)
                + " " + availability(available))
    }

    /// Gives the corrective of the agent of a session
    /// (``AgentCatalog/sessionAgent(named:)``) with the name of an agent
    /// that has `user-invocable: false`.
    ///
    /// - Parameters:
    ///   - name: The name that the caller gave.
    ///   - available: The names of the agents that a session can start now.
    /// - Returns: The two texts. The correction has the available names.
    static func notUserInvocableAgent(_ name: String, available: [String]) -> TwoPartText {
        TwoPartText(
            message: "The agent “\(name)” can’t be chosen for a session.",
            correction: "The agent \(name) has user-invocable: false, and a session cannot start it. "
                + availability(available))
    }

    /// Gives the corrective of `start agent` with the name of an agent that
    /// `Agent(a, b)` does not permit.
    ///
    /// - Parameters:
    ///   - name: The name that the model gave.
    ///   - available: The names of the agents that the tool can start now.
    /// - Returns: The two texts. The correction has the available names.
    static func notPermitted(_ name: String, available: [String]) -> TwoPartText {
        TwoPartText(
            message: "The agent “\(name)” isn’t available here.",
            correction: "You cannot start the agent \(name). \(availability(available))")
    }

    /// Gives the corrective of `start agent` in the tool of a run, with the
    /// name of the agent of that run.
    ///
    /// - Parameters:
    ///   - name: The name that the model gave: the agent of the run.
    ///   - available: The names of the agents that the tool can start now.
    /// - Returns: The two texts. The correction has the available names.
    static func ownAgent(_ name: String, available: [String]) -> TwoPartText {
        TwoPartText(
            message: "The agent “\(name)” can’t call itself.",
            correction: "You cannot start the agent \(name), because it is your own agent. Do this task yourself. "
                + availability(available))
    }

    /// Gives the corrective of `send agent` in the tool of a run, with the id
    /// of that run.
    ///
    /// - Parameter id: The id that the model gave: the id of the run.
    /// - Returns: The two texts.
    static func ownRun(_ id: String) -> TwoPartText {
        TwoPartText(
            message: "An agent can’t message itself.",
            correction: "The id \(id) is the id of your own run. You cannot send a message to your own run.")
    }

    /// Gives the two texts of `check agent`, `cancel agent`, or
    /// `send agent` with an id that no run of the caller has.
    ///
    /// - Parameters:
    ///   - id: The id that the model gave.
    ///   - ids: The ids of the runs of the caller.
    /// - Returns: The two texts. The correction has the ids of the caller.
    static func unknownRun(_ id: String, ids: [String]) -> TwoPartText {
        TwoPartText(
            message: "There’s no run with the ID “\(id)”.",
            correction: "\(noRun(id)) \(idsOfYourRuns(ids)) Call check agent with no id to see each of your runs.")
    }

    /// Gives the corrective of `check agent`, `cancel agent`, or `send agent`
    /// with the id of a run and the name of an agent that is not the agent of
    /// that run. The model probably means another run, thus nothing changes.
    ///
    /// - Parameters:
    ///   - id: The id of the run that the model gave.
    ///   - agent: The id of the agent of that run.
    ///   - name: The name of the agent that the model gave.
    ///   - ids: The ids of the runs of the caller.
    /// - Returns: The two texts. The correction has the ids of the caller.
    static func otherAgentOfRun(_ id: String, of agent: String, named name: String, ids: [String]) -> TwoPartText {
        TwoPartText(
            message: "That run belongs to the agent “\(agent)”, not “\(name)”, so nothing changed.",
            correction: "The run \(id) is a run of the agent \(agent), not of \(name). Nothing changed. "
                + "Give only the id of the run that you mean. " + idsOfYourRuns(ids))
    }

    /// Gives the sentence that lists the ids of the runs of the caller.
    ///
    /// - Parameter ids: The ids of the runs of the caller.
    /// - Returns: The sentence, or ``noRuns`` when there is no run.
    private static func idsOfYourRuns(_ ids: [String]) -> String {
        sentence(listing: ids, after: "The ids of your runs are:", whenEmpty: noRuns)
    }

    /// Gives the two texts of `check agent`, `cancel agent`, or
    /// `send agent` with the completion token of a pending call of another
    /// tool of the session, for example a code snippet.
    ///
    /// The token is not a run, and the result of the call comes to the
    /// session as a message when the call ends. Thus the text tells the
    /// model not to call a tool to wait for it or to check it.
    ///
    /// - Parameters:
    ///   - id: The id that the model gave: the completion token of the call.
    ///   - tool: The name of the tool that owns the call.
    /// - Returns: The two texts.
    static func pendingCallOfAnotherTool(_ id: String, tool: String) -> TwoPartText {
        TwoPartText(
            message: "That ID isn’t a run. It belongs to a request that’s still in progress.",
            correction: """
                The id \(id) is the completionToken of a pending call of the tool "\(tool)", not of an agent run. \
                The result of that call comes to you as a message when the call ends. Do not call a tool to wait \
                for it or to check it. Give check agent only the id of one of your runs.
                """)
    }

    /// Gives the sentence that no run has `id`.
    ///
    /// - Parameter id: The id that no run has.
    /// - Returns: "No run has the id `id`."
    private static func noRun(_ id: String) -> String {
        "No run has the id \(id)."
    }

    /// Gives the answer of `cancel agent`: the `CancelOutcome` of the run as
    /// text.
    ///
    /// For a run that ended before the cancel, the answer is "The run ended
    /// before the cancel.", then the detail of the final message. That
    /// detail is the report of the run, and it names the agent, thus the
    /// first sentence does not.
    ///
    /// - Parameters:
    ///   - outcome: What the cancel did.
    ///   - run: The run that the model cancelled.
    /// - Returns: The text of the outcome.
    static func cancel(_ outcome: CancelOutcome, of run: AgentRun) -> String {
        switch outcome {
        case .reported(let reported):
            "The cancel of \(run.subject) was sent (\(reported.rawValue)). The run stops when its current step ends."
        case .alreadySettled(let final):
            "The run ended before the cancel.\n\n\(final.detail)"
        case .unknownToken:
            noRun(run.id.description)
        }
    }

    /// Gives the answer of `send agent` when the run accepted the message.
    ///
    /// - Parameter run: The run that got the message.
    /// - Returns: "The message was sent to Agent `name` (`id`)." and where
    ///   the final message of the run comes.
    static func messageSent(to run: AgentRun) -> String {
        "The message was sent to \(run.subject). Its final message comes to you as mail."
    }

    /// Gives the corrective of `send agent` for a run that ended, or that
    /// started to end, before the message.
    ///
    /// - Parameters:
    ///   - id: The id of the run.
    ///   - state: The final state of the run.
    /// - Returns: The two texts. The correction is "The run `id` ended
    ///   (`state`), and it gets no more messages." and what the model can do
    ///   now.
    static func runEnded(id: String, state: AgentRunState) -> TwoPartText {
        TwoPartText(
            message: "This run has already ended.",
            correction: "The run \(id) ended (\(stateName(state))), and it gets no more messages. Start a new run.")
    }

    /// Gives the one word that names `state`.
    ///
    /// - Parameter state: A state of a run.
    /// - Returns: `running`, `finished`, `failed`, or `cancelled`.
    private static func stateName(_ state: AgentRunState) -> String {
        switch state {
        case .running:
            "running"
        case .finished:
            "finished"
        case .failed:
            "failed"
        case .cancelled:
            "cancelled"
        }
    }

    /// Gives the sentence that names the agents that the tool can start.
    ///
    /// - Parameter names: The names, in catalog order.
    /// - Returns: The names, or ``noAgents`` when there are none.
    private static func availability(_ names: [String]) -> String {
        sentence(listing: names, after: "The agents that you can start are:", whenEmpty: noAgents)
    }

    /// Gives one sentence that lists names or ids.
    ///
    /// - Parameters:
    ///   - items: The names or ids, in their order.
    ///   - lead: The start of the sentence, with its colon.
    ///   - emptyText: The text when there are no items.
    /// - Returns: The sentence, or `emptyText`.
    private static func sentence(listing items: [String], after lead: String, whenEmpty emptyText: String) -> String {
        items.isEmpty ? emptyText : "\(lead) \(items.joined(separator: listSeparator))."
    }
}
