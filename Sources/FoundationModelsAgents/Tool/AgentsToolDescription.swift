import FoundationModelsExtras
import ULID

/// Builds the description of the `agents` tool.
///
/// A model reads the description of a tool before it plans, thus the
/// description is where the model learns which agents it can start. The
/// text has the fixed sentences, which tell the model what work to give to
/// an agent, how to pick the agent, and how to delegate. Then the list of
/// the agents follows.
///
/// The list has a character limit. The limit counts the list only, thus the
/// fixed sentences take no room from it and are never cut. The builder tries
/// four forms in order and uses the first one that fits the limit:
///
/// 1. One `- name: description` line for each agent.
/// 2. The same lines, with each long description cut to the longest length
///    that fits the limit. The ellipsis marks each cut.
/// 3. The names only, on one comma-separated line.
/// 4. As many names as fit, then a line with the count of the names that are
///    not listed and the `list agents` call that shows them.
///
/// An empty catalog gives the no-agents line in place of the list.
///
/// A tool with only the message operations has the short ``messaging``
/// text in place of the fixed sentences and the list.
///
/// The tool of a run that has a caller ends with the caller sentence
/// (``addingCaller(to:callerID:)``): the id of the caller session, and how
/// to send a message to it.
enum AgentsToolDescription {
    /// One agent of the list: its name and its description.
    struct Entry: Sendable {
        /// The name of the agent.
        let name: String

        /// The description of the agent, or `nil` when it has none.
        let description: String?
    }

    /// The words that name the `agents` tool in the delegation sentence.
    private static let toolReference = #"the tool "\#(ToolVocabulary.agentsToolName)""#

    /// The words before the JSON arguments of each call that the text tells
    /// the model to make. Each call names the `agents` tool, thus a model
    /// does not call an op name as a tool.
    private static let callPrefix = "call \(toolReference) with the arguments"

    /// The JSON arguments of a `list agents` call with no filter.
    private static let listCall = #"{"op": "list agents"}"#

    /// The sentence that tells that the value of `op` is not a tool name.
    private static let opSentence = #"The value of "op" is an operation of \#(toolReference), not the name of a tool."#

    /// The delegation sentence: how to give a task to an agent. The fixed
    /// sentences hold it, and the answer of `list agents` ends with it.
    ///
    /// The sentence names the `agents` tool, and it tells that the value of
    /// `op` is not a tool name. Without these words, a small model called
    /// the op name "start agent" as the name of a tool, and the Router
    /// rejected that call as `undeclared_tool`.
    static let delegationSentence = """
        To give a task to an agent, \(callPrefix) {"op": "start agent", \
        "name": "<name>", "prompt": "<the full task>"}. \(opSentence)
        """

    /// The sentences that tell the model which work to give to an agent, and
    /// which agent to give it to.
    ///
    /// The rule is about the size of the work, not only about a match of
    /// words. An agent gets a whole unit of work: work that needs many reads,
    /// a long output, or a loop of fixes and tests. The model does a task of
    /// one step itself. In a SWE-bench run of 2026-10-18, the older text
    /// ("compare each task with the description of each agent") gave 2
    /// `agents` calls in 16 instances and no started agent.
    ///
    /// The model gives the work to the agent whose description matches it.
    /// When the list is cut or no listed agent matches, the model calls
    /// `list agents`. When no agent matches after that, the model does the
    /// work itself.
    ///
    /// The list of the tool of a run does not hold the agent of that run
    /// (``AgentsToolContext/canStart(_:)``). Thus a model of a run cannot
    /// match its own entry and give its own task to a new run of its own
    /// agent.
    private static let matchSentences = """
        Each agent in the list below has a name and a description of the work that it does. Give an agent \
        a whole unit of work: work that needs many reads, a long output, or a loop of fixes and tests. Do a \
        task of one step yourself. Give the work to the agent whose description matches it. When the list \
        does not show all the agents or their descriptions, or when no agent in the list matches the work, \
        \(callPrefix) \(listCall). When no agent matches the work after that, do the work yourself.
        """

    /// The sentence that tells the model to ask an agent that changes files
    /// to commit often. Each commit is a point that the work can go back to.
    private static let commitSentence = """
        When the agent changes files, tell it in the prompt to commit after each step that works, so that \
        each commit is a point to undo to.
        """

    /// The sentence that names the write operations and the `layer` option
    /// (AG-9). The values of `layer` are the values of the `layer` option of
    /// the `skills` tool. The sentence does not hold the word "default": the
    /// description never names the default agent.
    private static let writeSentence = """
        To make or change an agent, use the op "add agent" or "edit agent". "trash agent" (or "remove agent") \
        moves an agent to the Trash, "restore agent" puts it back, and only "empty trash" deletes it for good. \
        Each takes the optional "layer" user (for all projects) or project (for this project only). With no \
        "layer", "add agent" writes user, and "edit agent" and "trash agent" write the highest layer that holds \
        the agent: project before user.
        """

    /// The fixed sentences: what an agent is, which work to give to which
    /// agent, what to put in the prompt, how to write an agent, and how to
    /// delegate.
    ///
    /// The sentences end with `PendingRunEnvelope.pendingWorkInstruction` of
    /// FoundationModelsExtras, which the pending text of `start agent` also
    /// builds on. That text tells how the result arrives, thus the sentence
    /// before it names only the pending answer and does not say it again.
    ///
    /// The sentences do not point to `check agent`. The pending-work text
    /// says that the model does not need to wait for the result or check on
    /// it, and a pointer to a check operation tells the model to check. The
    /// descriptions of the Multitool package have no such pointer for the
    /// same reason.
    private static let fixedSentences = """
        An agent is a model session that works in the background. \(matchSentences) Each agent starts with \
        an empty context and sees only the prompt that you give it, so put the full task and all that the \
        agent needs in the prompt. \(commitSentence) \(writeSentence) \
        \(delegationSentence) When the agent finishes in a few seconds, the call gives its final \
        message. Else the call gives a pending answer, and the agent works in the background. \
        \(PendingRunEnvelope.pendingWorkInstruction)
        """

    /// The description of a tool with only the message operations. It names
    /// no agent and no `start agent`, because that tool cannot start a run.
    static let messaging = """
        This tool sends messages. To send a message to a run, \(callPrefix) \
        {"op": "send agent", "id": "<id>", "message": "<the message>"}. \(opSentence) \
        You continue to work after the message is sent.
        """

    /// The line that replaces the list when no agent is visible.
    private static let noAgentsLine = "No agents are installed now."

    /// The words after the count on the last line of form 4: the `list
    /// agents` call that shows the agents that are not listed.
    private static let notListedNote = "more agents are not listed. To see them, \(callPrefix) \(listCall)."

    /// The character at the end of a cut description.
    private static let ellipsis = "…"

    /// The text between two blocks of the description: between the fixed
    /// sentences and the list, and before the caller sentence.
    private static let listSeparator = "\n\n"

    /// The text between two lines of the list.
    private static let lineBreak = "\n"

    /// The text between two names of forms 3 and 4.
    private static let nameSeparator = ", "

    /// Builds the description for `agents`.
    ///
    /// - Parameters:
    ///   - agents: The agents that the tool can start, in list order.
    ///   - characterLimit: The most characters that the list can have, or
    ///     `nil` for the full list. The fixed sentences do not count against
    ///     it.
    /// - Returns: The fixed sentences, then the list, or the no-agents line
    ///   for an empty `agents`.
    static func make(agents: [Entry], characterLimit: Int?) -> String {
        let list = agents.isEmpty ? noAgentsLine : list(for: agents, characterLimit: characterLimit)
        return fixedSentences + listSeparator + list
    }

    /// Adds the caller sentence to `description` when the run has a caller.
    ///
    /// The sentence names the id of the session that started the run, and
    /// tells how to send a message to it with `send caller`.
    ///
    /// - Parameters:
    ///   - description: The description of the tool.
    ///   - callerID: The id of the session of the caller, or `nil` when the
    ///     run has no caller.
    /// - Returns: `description`, then a blank line and the caller sentence.
    ///   With no caller, `description` with no change.
    static func addingCaller(to description: String, callerID: ULID?) -> String {
        guard let callerID else {
            return description
        }
        return description + listSeparator + callerSentence(callerID: callerID)
    }

    /// Gives the caller sentence: the id of the caller session, the
    /// `send caller` call that sends a message to it, and the rule that a
    /// message is only for a critical error that the run cannot recover
    /// from. Each message wakes the caller: seen live, a tester sent 11
    /// "still running" messages in 5 minutes, and each one started an
    /// answer of the root.
    ///
    /// - Parameter callerID: The id of the session of the caller.
    /// - Returns: The sentence.
    private static func callerSentence(callerID: ULID) -> String {
        """
        The session that started you has the id \(callerID). \
        Send a message to it with {"op": "send caller", "message": "..."}. \
        Each message wakes it. Send one only for a critical error that you cannot recover from. \
        Your final report comes to it on its own when you are done.
        """
    }

    /// Gives one `- name: description` line for each agent, each description
    /// on one line and not cut. The answer of `list agents` uses these lines.
    ///
    /// - Parameter agents: The agents, in list order.
    /// - Returns: The lines, joined with line breaks.
    static func lines(for agents: [Entry]) -> String {
        describedList(oneLineEntries(agents))
    }

    /// Puts the description of each agent on one line.
    ///
    /// - Parameter agents: The agents, in list order.
    /// - Returns: The same agents, each description on one line.
    private static func oneLineEntries(_ agents: [Entry]) -> [Entry] {
        agents.map { Entry(name: $0.name, description: $0.description.map(oneLine)) }
    }

    /// Gives the list of the first form that fits `characterLimit`.
    ///
    /// - Parameters:
    ///   - agents: The agents of the list. It is not empty.
    ///   - characterLimit: The most characters that the list can have, or
    ///     `nil` for the full list.
    /// - Returns: The list.
    private static func list(for agents: [Entry], characterLimit: Int?) -> String {
        let oneLineAgents = oneLineEntries(agents)
        let names = agents.map(\.name)
        let fullList = describedList(oneLineAgents)
        guard let characterLimit, fullList.count > characterLimit else { return fullList }
        if let cutList = cutList(of: oneLineAgents, characterLimit: characterLimit) { return cutList }
        let nameLine = names.joined(separator: nameSeparator)
        return nameLine.count <= characterLimit ? nameLine : partialNameList(names, characterLimit: characterLimit)
    }

    /// Gives the described list with the long descriptions cut to one length:
    /// the longest length that fits `characterLimit`.
    ///
    /// - Parameters:
    ///   - agents: The agents, each description on one line.
    ///   - characterLimit: The most characters that the list can have.
    /// - Returns: The list, or `nil` when no character of a cut description
    ///   fits beside its ellipsis.
    private static func cutList(of agents: [Entry], characterLimit: Int) -> String? {
        let lengths = agents.map { $0.description?.count ?? 0 }
        let room = characterLimit - (describedList(agents).count - lengths.reduce(0, +))
        let candidates = ellipsis.count + 1..<max(ellipsis.count + 1, lengths.max() ?? 0)
        guard
            let length = candidates.last(where: { length in
                lengths.reduce(0) { $0 + min($1, length) } <= room
            })
        else { return nil }
        return describedList(
            agents.map { agent in Entry(name: agent.name, description: agent.description.map { cut($0, to: length) }) })
    }

    /// Gives one line for each agent: `- name: description`, or `- name`
    /// when the agent has no description.
    ///
    /// - Parameter agents: The agents, each description on one line.
    /// - Returns: The lines, joined with line breaks.
    private static func describedList(_ agents: [Entry]) -> String {
        agents.lazy.map { agent in
            agent.description.map { "- \(agent.name): \($0)" } ?? "- \(agent.name)"
        }.joined(separator: lineBreak)
    }

    /// Puts `text` on one line: each run of white space becomes one space.
    ///
    /// - Parameter text: A description.
    /// - Returns: The description on one line, with no white space at the
    ///   start or the end.
    static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Cuts `text` to `length` characters.
    ///
    /// - Parameters:
    ///   - text: A description on one line.
    ///   - length: The most characters of the result, with the ellipsis.
    /// - Returns: `text` when it fits, otherwise its first characters and the
    ///   ellipsis, `length` characters in all.
    private static func cut(_ text: String, to length: Int) -> String {
        guard text.count > length else {
            return text
        }
        return text.prefix(length - ellipsis.count) + ellipsis
    }

    /// Gives as many names as fit `characterLimit` on one line, then the line
    /// that counts the names that are not listed.
    ///
    /// The count line always shows, thus the model always learns that the
    /// list is not complete. When no name fits beside it, the count line is
    /// the whole list.
    ///
    /// - Parameters:
    ///   - names: Each name, in list order.
    ///   - characterLimit: The most characters that the list can have.
    /// - Returns: The names that fit and the count line.
    private static func partialNameList(_ names: [String], characterLimit: Int) -> String {
        let shownCount = names.indices.prefix { index in
            partialList(names, shownCount: index + 1).count <= characterLimit
        }.count
        return partialList(names, shownCount: shownCount)
    }

    /// Gives the first `shownCount` names on one line, then the line that
    /// counts the other names.
    ///
    /// - Parameters:
    ///   - names: Each name, in list order.
    ///   - shownCount: The number of names to show.
    /// - Returns: The name line and the count line, or the count line only
    ///   when `shownCount` is zero.
    private static func partialList(_ names: [String], shownCount: Int) -> String {
        let countLine = notListedLine(count: names.count - shownCount)
        guard shownCount > 0 else {
            return countLine
        }
        return names.prefix(shownCount).joined(separator: nameSeparator) + lineBreak + countLine
    }

    /// Gives the line that counts the names that are not listed.
    ///
    /// - Parameter count: The number of names that are not listed.
    /// - Returns: The count line.
    private static func notListedLine(count: Int) -> String {
        "\(count) \(notListedNote)"
    }
}

extension AgentsToolDescription.Entry {
    /// The text after the name of an agent that is off.
    private static let disabledMark = " (enabled: false)"

    /// Makes the entry of an agent of the catalog: its id and its
    /// description. The name of an agent that is off ends with
    /// ` (enabled: false)`.
    ///
    /// - Parameter definition: The agent.
    init(_ definition: AgentDefinition) {
        self.init(
            name: definition.id + (definition.isEnabled ? "" : Self.disabledMark), description: definition.description)
    }
}
