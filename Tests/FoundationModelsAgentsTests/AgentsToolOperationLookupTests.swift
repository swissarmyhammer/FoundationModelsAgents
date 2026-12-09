import FoundationModels
import FoundationModelsExtras
import Testing

@testable import FoundationModelsAgents

/// Pins the operation that the shared `OperationLookup` of Extras gives for a
/// call of the `agents` tool.
///
/// A rule gate and the delegation hint of the Router ask the lookup which
/// operation a call runs. The lookup asks the tool, and the tool resolves the
/// op as its own call does: the short model form, each verb synonym and the
/// verb families give the declared name, for example `start agent`. A call
/// that the tool refuses gives no operation.
@Suite("Agents tool operation lookup")
struct AgentsToolOperationLookupTests {
    /// The forms of the op of `start agent` that a model can send: the short
    /// model form, the declared name, the synonyms, and the family word alone.
    private static let startForms = ["start", "start agent", "run agent", "use agent", "run"]

    /// The short model form of each other operation, with its declared name.
    private static let shortForms = [
        ("check", "check agent"), ("send", "send agent"), ("cancel", "cancel agent"), ("search", "search agents")
    ]

    /// An agent of the fixture library.
    private static let agent = "code-reviewer"

    /// A second agent of the fixture library.
    private static let otherAgent = "planner"

    /// The prompt of a `start agent` call.
    private static let prompt = "Review the parser."

    /// The fields of a `start agent` call that names two agents, with no
    /// `op`.
    private static let twoAgentsFields = ["name": agent, "agent": otherAgent, "prompt": prompt]

    /// A `start agent` call that names two agents.
    private static let twoAgentsCall = GeneratedContent(properties: [
        "op": StartAgent.opString, "name": agent, "agent": otherAgent, "prompt": prompt
    ])

    /// Gives the answer of the lookup of the tool of `harness` for a call
    /// with the op `op` and no other field.
    ///
    /// - Parameters:
    ///   - op: The op of the call.
    ///   - harness: The harness that holds the tool.
    /// - Returns: The answer of the lookup.
    private static func answer(op: String, in harness: AgentsToolHarness) -> OperationLookup.Answer {
        OperationLookup(tools: [harness.tool]).operation(tool: harness.tool.name, op: op)
    }

    @Test("each form of the op of start agent gives start agent", arguments: startForms)
    func startFormGivesStartAgent(op: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(Self.answer(op: op, in: harness).descriptor?.opString == StartAgent.opString)
    }

    @Test("the short model form of an operation gives its declared name", arguments: shortForms)
    func shortFormGivesTheDeclaredName(op: String, declared: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(Self.answer(op: op, in: harness).descriptor?.opString == declared)
    }

    @Test("an unknown op gives no operation")
    func unknownOpGivesNoOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(Self.answer(op: "fly agent", in: harness) == .unresolved)
    }

    @Test("an op on a schedule gives no operation")
    func scheduleOpGivesNoOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(Self.answer(op: "start schedule", in: harness) == .unresolved)
    }

    @Test("a call that names two agents gives no operation")
    func twoAgentsGiveNoOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let answer = OperationLookup(tools: [harness.tool])
            .operation(tool: harness.tool.name, arguments: Self.twoAgentsCall)

        #expect(answer == .unresolved)
    }

    @Test("perform gives the answer that a call gives")
    func performGivesTheAnswerOfACall() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.tool.perform(GeneratedContent(properties: ["op": "list agents"]))

        #expect(try await answer == harness.call("list agents"))
    }

    @Test("perform throws the corrective that a call gives for two agents")
    func performThrowsTheCorrective() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let corrective = try await harness.call("start agent", Self.twoAgentsFields)

        let refusal = await #expect(throws: AgentsToolRefusal.self) {
            try await harness.tool.perform(Self.twoAgentsCall)
        }

        #expect(refusal?.toolAnswer == corrective)
    }

    @Test("the lookup finds the tool as an operation tool")
    func lookupFindsTheTool() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(OperationLookup.describing(harness.tool)?.name == harness.tool.name)
    }
}
