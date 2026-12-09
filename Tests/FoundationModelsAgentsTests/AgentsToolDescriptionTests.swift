import FoundationModelsExtras
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins the description of the `agents` tool.
///
/// The description has the fixed sentences, which are never cut, then the
/// guidance of the group `agents`, then the model-visible agents. The text
/// names only the operations of the model view. With no character limit, the list is the full list.
/// With a limit, the list has the first form that fits: full lines,
/// descriptions cut to the longest length that fits, names only, and as many
/// names as fit with a count of the other names. An empty catalog gives one
/// line.
@Suite("Agents tool description")
struct AgentsToolDescriptionTests {
    // MARK: - Constants

    /// The sentences of the fixed sentences that Agents owns, word for word.
    /// The shared pending-work text follows them in the description. That
    /// text tells the model not to call a tool to check, thus these
    /// sentences do not point to `check agent`.
    private static let agentsSentences =
        "An agent is a model session that works in the background. Each agent in the list below has a name "
        + "and a description of the work that it does. Give an agent a whole unit of work: work that needs "
        + "many reads, a long output, or a loop of fixes and tests. Do a task of one step yourself. Give "
        + "the work to the agent whose description matches it. When the list does not show all the agents or "
        + "their descriptions, or when no agent in the list matches the work, call the tool \"agents\" with "
        + #"the arguments {"op": "search agents", "query": "<the work>"}. When no agent matches the work after "#
        + "that, do the work yourself. Each agent starts with an empty context and sees only the prompt "
        + "that you give it, so put the full task and all that the agent needs in the prompt. When the agent "
        + "changes files, tell it in the prompt to commit after each step that works, so that each commit "
        + "is a point to undo to. "
        + #"To give a task to an agent, call the tool "agents" with the arguments {"op": "start agent", "#
        + #""name": "<name>", "prompt": "<the full task>"}. The value of "op" is an operation of the tool "#
        + #""agents", not the name of a tool. When the agent finishes in a few seconds, the call gives its "#
        + "final message. Else the call gives a pending answer, and the agent works in the background. "

    /// The fixed sentences of the description: ``agentsSentences``, then the
    /// shared pending-work text. The tests compare a full description with
    /// this value to check the composition of the description. They pin
    /// only the Agents wording with literals. FoundationModelsExtras owns
    /// the shared text, and its test
    /// `PendingRunEnvelopeTests.approvedPendingWorkInstruction` pins it word
    /// for word. Thus this package holds no copy of it.
    private static let fixedSentences = agentsSentences + PendingRunEnvelope.pendingWorkInstruction

    /// The text between the fixed sentences and the agent list.
    private static let listSeparator = "\n\n"

    /// The words after the count on the count line of the partial form,
    /// word for word.
    private static let notListedNote =
        #"more agents are not listed. To find them, call the tool "agents" with the arguments "#
        + #"{"op": "search agents", "query": "<the work>"}."#

    /// The line of an empty catalog.
    private static let noAgentsLine = "No agents are installed now."

    /// The number of characters of a description that is too long for the
    /// cut form to keep.
    private static let longDescriptionLength = 300

    /// A limit that each list of these tests fits.
    private static let largeLimit = 100_000

    /// The first agent of the small catalog.
    private static let alpha = AgentsToolDescription.Entry(name: "alpha", description: "Reads the code.")

    /// The second agent of the small catalog.
    private static let beta = AgentsToolDescription.Entry(name: "beta", description: "Writes the tests.")

    /// An agent with no description.
    private static let gamma = AgentsToolDescription.Entry(name: "gamma", description: nil)

    /// An agent whose description is longer than the cut.
    private static let verbose = AgentsToolDescription.Entry(
        name: "verbose", description: String(repeating: "x", count: longDescriptionLength))

    /// The number of characters that each long name adds to its short name.
    private static let longNameSuffixLength = 60

    /// Three agents whose names do not fit on one line beside the count
    /// line, thus only the partial form can fit a small limit.
    private static let longNamedAgents = ["alpha", "beta", "gamma"].map { shortName in
        AgentsToolDescription.Entry(
            name: shortName + "-" + String(repeating: "x", count: longNameSuffixLength), description: nil)
    }

    // MARK: - The four forms

    @Test func theFullFormGivesOneLineForEachAgent() {
        let description = AgentsToolDescription.make(
            agents: [Self.alpha, Self.beta, Self.gamma], characterLimit: Self.largeLimit, groupGuidance: [])

        #expect(
            description
                == Self.fixedSentences + Self.listSeparator
                + "- alpha: Reads the code.\n- beta: Writes the tests.\n- gamma")
    }

    @Test func theFullFormPutsAMultiLineDescriptionOnOneLine() {
        let spread = AgentsToolDescription.Entry(name: "spread", description: "Reads\n  the   code.")

        let description = AgentsToolDescription.make(
            agents: [spread], characterLimit: Self.largeLimit, groupGuidance: [])

        #expect(description.hasSuffix(Self.listSeparator + "- spread: Reads the code."))
    }

    /// The limit is the only source of the cut: the long description gets
    /// each character that the limit leaves, and the short one stays whole.
    @Test(arguments: [1, 50, longDescriptionLength - 20])
    func theCutFormGivesEachDescriptionAsMuchAsFits(missing: Int) {
        let listStart = "- alpha: Reads the code.\n- verbose: "
        let limit = listStart.count + Self.longDescriptionLength - missing
        let cutDescription = String(repeating: "x", count: Self.longDescriptionLength - missing - 1) + "…"

        let description = AgentsToolDescription.make(
            agents: [Self.alpha, Self.verbose], characterLimit: limit, groupGuidance: [])

        #expect(description == Self.fixedSentences + Self.listSeparator + listStart + cutDescription)
    }

    @Test func theNamesFormGivesTheNamesOnOneLine() {
        let nameLine = "alpha, beta, gamma"

        let description = AgentsToolDescription.make(
            agents: [Self.alpha, Self.beta, Self.gamma], characterLimit: nameLine.count, groupGuidance: [])

        #expect(description == Self.fixedSentences + Self.listSeparator + nameLine)
    }

    @Test func thePartialFormGivesTheNamesThatFitAndTheCountOfTheOthers() throws {
        let firstName = try #require(Self.longNamedAgents.first?.name)
        let countLine = "2 " + Self.notListedNote
        let list = firstName + "\n" + countLine

        let description = AgentsToolDescription.make(
            agents: Self.longNamedAgents, characterLimit: list.count, groupGuidance: [])

        #expect(description == Self.fixedSentences + Self.listSeparator + list)
    }

    @Test func thePartialFormGivesOnlyTheCountLineWhenNoNameFits() {
        let countLine = "3 " + Self.notListedNote

        let description = AgentsToolDescription.make(
            agents: Self.longNamedAgents, characterLimit: countLine.count, groupGuidance: [])

        #expect(description == Self.fixedSentences + Self.listSeparator + countLine)
    }

    // MARK: - The empty catalog

    @Test func anEmptyCatalogGivesTheNoAgentsLine() {
        let description = AgentsToolDescription.make(agents: [], characterLimit: Self.largeLimit, groupGuidance: [])

        #expect(description == Self.fixedSentences + Self.listSeparator + Self.noAgentsLine)
    }

    // MARK: - The fixed sentences

    @Test(arguments: [largeLimit, 1, 0])
    func theFixedSentencesAreCompleteAtEachLimit(limit: Int) {
        let description = AgentsToolDescription.make(
            agents: [Self.alpha, Self.beta, Self.verbose], characterLimit: limit, groupGuidance: [])

        #expect(description.hasPrefix(Self.fixedSentences + Self.listSeparator))
    }

    /// This test pins only the Agents part of the fixed sentences: the
    /// literal ``agentsSentences``. It also checks the composition: the
    /// shared pending-work text follows those sentences, and the list
    /// follows the shared text. FoundationModelsExtras owns the shared text,
    /// and its test `PendingRunEnvelopeTests.approvedPendingWorkInstruction`
    /// pins it word for word. Thus the texts of the packages cannot drift
    /// apart. `AgentsToolMountTests` checks the same composition for the
    /// pending text of `start agent`.
    @Test func theFixedSentencesAreTheAgentsSentencesThenThePendingWorkInstruction() {
        let description = AgentsToolDescription.make(agents: [], characterLimit: Self.largeLimit, groupGuidance: [])

        #expect(
            description
                == Self.agentsSentences + PendingRunEnvelope.pendingWorkInstruction
                + Self.listSeparator + Self.noAgentsLine)
    }

    /// The pending-work text tells how the result arrives, thus the fixed
    /// sentences say it one time: they hold the shared text one time, and
    /// the sentence before it names only the pending answer.
    @Test func theFixedSentencesSayHowTheResultArrivesOneTime() {
        let arrives = "will arrive"

        let description = AgentsToolDescription.make(agents: [], characterLimit: Self.largeLimit, groupGuidance: [])

        #expect(PendingRunEnvelope.pendingWorkInstruction.contains(arrives))
        #expect(description.components(separatedBy: arrives).count == 2)
        #expect(description.components(separatedBy: PendingRunEnvelope.pendingWorkInstruction).count == 2)
    }

    // MARK: - The delegation sentence

    /// A small model called the op name "start agent" as the name of a tool,
    /// and the Router rejected that call as `undeclared_tool`. Thus the
    /// delegation sentence names the `agents` tool, and it tells that the
    /// value of `op` is not a tool name.
    @Test func theDelegationSentenceNamesTheToolAndTellsThatTheOpIsNotATool() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let toolReference = #"the tool "\#(harness.tool.name)""#

        let sentence = AgentsToolDescription.delegationSentence

        #expect(sentence.hasPrefix("To give a task to an agent, call \(toolReference) with the arguments "))
        #expect(sentence.hasSuffix(#"The value of "op" is an operation of \#(toolReference), not the name of a tool."#))
    }

    // MARK: - The tool

    @Test func theToolDescriptionHoldsNoAgentThatTheModelCannotStart() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let description = harness.tool.description

        #expect(description.hasPrefix(Self.fixedSentences))
        #expect(description.contains("- code-reviewer: "))
        #expect(description.contains("- internal-helper: "))
        #expect(description.contains("- lead: "))
        #expect(description.contains("- test-writer: "))
        #expect(!description.contains("release-manager"))
    }

    @Test func theToolDescriptionHoldsOnlyTheAllowedNames() async throws {
        let harness = try await AgentsToolHarness.make(allowedNames: ["code-reviewer", "test-writer"])
        defer { try? harness.delete() }

        let description = harness.tool.description

        #expect(description.contains("- code-reviewer: "))
        #expect(description.contains("- test-writer: "))
        #expect(!description.contains("- internal-helper"))
        #expect(!description.contains("- lead"))
        #expect(!description.contains("release-manager"))
    }

    @Test func theCharacterLimitReachesTheToolDescription() async throws {
        let nameLine = "code-reviewer, internal-helper, lead, test-writer"
        let harness = try await AgentsToolHarness.make(catalogCharacterLimit: nameLine.count)
        defer { try? harness.delete() }

        #expect(
            harness.tool.description
                == Self.fixedSentences + Self.listSeparator + (try Self.groupBlock(of: harness)) + Self.listSeparator
                + nameLine)
    }

    @Test func theGroupGuidanceIsBetweenTheFixedSentencesAndTheList() {
        let guidance = ["Agents are managed through GraphQL, in the group agents.", "Queries: list."]

        let description = AgentsToolDescription.make(agents: [Self.alpha], characterLimit: nil, groupGuidance: guidance)

        #expect(
            description
                == Self.fixedSentences + Self.listSeparator + guidance.joined(separator: "\n") + Self.listSeparator
                + "- alpha: Reads the code.")
    }

    @Test func withNoLimitTheListIsTheFullList() throws {
        let description = String(repeating: "x", count: Self.largeLimit)
        let agent = AgentsToolDescription.Entry(name: "large", description: description)

        let text = AgentsToolDescription.make(agents: [agent, Self.alpha], characterLimit: nil, groupGuidance: [])

        #expect(text.hasSuffix(Self.listSeparator + "- large: \(description)\n- alpha: Reads the code."))
    }

    @Test func theToolDescriptionOfAnEmptyCatalogHoldsTheNoAgentsLine() async throws {
        let (harness, layer) = try await AgentsToolHarness.makeEmpty()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        #expect(
            harness.tool.description
                == Self.fixedSentences + Self.listSeparator + (try Self.groupBlock(of: harness)) + Self.listSeparator
                + Self.noAgentsLine)
    }

    /// Gives the block of the guidance of the group `agents` in the
    /// description of a tool: the lines of
    /// `GraphQLCatalogGroup.toolGuidance(operations:)` of Extras.
    ///
    /// - Parameter harness: The harness of the tool.
    /// - Returns: The block.
    /// - Throws: The error of the endpoint.
    private static func groupBlock(of harness: AgentsToolHarness) throws -> String {
        try harness.runHarness.registry.agentsGraph().catalogGroup.toolGuidance().joined(separator: "\n")
    }

    // MARK: - The caller sentence

    @Test func aDescriptionWithNoCallerIsNotChanged() {
        #expect(AgentsToolDescription.addingCaller(to: Self.fixedSentences, callerID: nil) == Self.fixedSentences)
    }

    @Test func aDescriptionWithACallerEndsWithTheCallerSentence() {
        let callerID = ULID()

        let description = AgentsToolDescription.addingCaller(to: Self.fixedSentences, callerID: callerID)

        #expect(description == Self.fixedSentences + Self.listSeparator + Self.callerSentence(callerID))
    }

    @Test("the tool of a run with a caller link names the caller id, with each grant",
          arguments: [AgentsToolContext.Grant.full, .messagingOnly])
    func theToolOfARunWithACallerNamesTheCallerID(grant: AgentsToolContext.Grant) async throws {
        let harness = try await AgentsToolHarness.make(
            script: ScriptedAgentScript([
                ScriptedAgentPlay(key: Self.rootKey, steps: [Self.probeStep, .finalText(Self.rootText)]),
                ScriptedAgentPlay(key: Self.childPrompt, steps: [.finalText(Self.rootText)])
            ]))
        defer { try? harness.delete() }
        let probe = AgentStartProbe { context in
            try await harness.runHarness.start(AgentRunTests.reviewer, prompt: Self.childPrompt, context: context)
        }
        let root = AgentRunHarness.makeRootSession(
            on: harness.runHarness.profile.standard, instructions: Self.rootKey, tools: [probe])

        _ = try await root.respond(to: Self.rootText)
        let started = try #require(probe.started)
        _ = await started.run.finalState()
        await root.close()
        let call = try #require(started.context)
        let link = AgentsToolContext.CallerLink(sessionID: call.sessionID, route: .call(call))
        let tool = try await AgentsTool.make(
            context: AgentsToolContext(
                runner: harness.runner, allowedNames: nil, parent: nil, callerLink: link, grant: grant))

        #expect(tool.description.hasSuffix(Self.listSeparator + Self.callerSentence(root.id)))
    }

    @Test func makeBeforeTheFirstLoadThrowsCatalogNotLoaded() async throws {
        let runHarness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? runHarness.delete() }
        let registry = AgentRegistry(stack: FixtureLibrary.stack(), watchService: nil)
        let context = AgentsToolContext(
            runner: AgentRunner(registry: registry, environment: runHarness.environment))

        await #expect(throws: AgentRunnerError.catalogNotLoaded) {
            try await AgentsTool.make(context: context)
        }
        try await registry.load()
        let tool = try await AgentsTool.make(context: context)

        #expect(tool.description.contains("- code-reviewer: "))
    }

    // MARK: - Support of the caller sentence

    /// The key of the play of the root session. It is its instructions.
    private static let rootKey = "description-root-key"

    /// The prompt and the answer of the root session.
    private static let rootText = "Start the review."

    /// The prompt of the run that the probe starts. It is also the key of its
    /// play.
    private static let childPrompt = "description-child-key: review the parser"

    /// The step of the root session that calls the probe tool.
    private static let probeStep = ScriptedAgentStep.toolCall(
        name: AgentStartProbe.toolName, argumentsJSON: #"{"text":"start"}"#)

    /// The caller sentence, word for word from the task of `send caller`.
    ///
    /// - Parameter callerID: The id of the session of the caller.
    /// - Returns: The sentence.
    private static func callerSentence(_ callerID: ULID) -> String {
        "The session that started you has the id \(callerID). "
            + #"Send a message to it with {"op": "send caller", "message": "..."}. "#
            + "Each message wakes it. Send one only for a critical error that you cannot recover from. "
            + "Your final report comes to it on its own when you are done."
    }
}
