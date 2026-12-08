import FoundationModelsExtras
import Operations
import Testing

@testable import FoundationModelsAgents

/// The read-only marks of the operations of the `agents` tool, and the first
/// sentence of each operation that changes something.
///
/// A model gets only the first sentence of an operation with no mark. Thus the
/// sentence names the worst effect: what the operation removes, replaces, stops
/// or starts.
@Suite("Operation marks")
struct OperationMarkTests {
    /// The operations that only read, in tool order.
    private static let readOnly = [
        "list agents", "show agent", "search agents", "list diagnostics", "list schedules",
        "show schedule"
    ]

    /// The first sentence of each operation with no mark, in tool order.
    ///
    /// `check agent` has no mark: it records the check, and the next check tells
    /// if something changed after it.
    private static let firstSentences = [
        "start agent: Start an agent on a task.",
        "check agent: Get the state of a run.",
        "cancel agent: Stop a run and the runs that it started, before their work is done.",
        "add agent: Make a new agent: write its AGENT.md in the user or the project layer.",
        "edit agent: Change the given fields of an agent, or replace the full text of one file of its folder with content.",
        "trash agent: Move an agent folder, with all its files, to the Trash of its layer.",
        "restore agent: Put an agent from the Trash back in its layer.",
        "empty trash: Delete agents in the Trash for good, with no way to restore them.",
        "enable agent: Enable an agent in its AGENT.md, so that it can start.",
        "disable agent: Disable an agent in its AGENT.md, so that it cannot start until you enable it.",
        "tag agent: Add tags to an agent, thus #tag in a search or a filter finds it.",
        "untag agent: Remove tags from an agent: from its AGENT.md and from its entry in the facts file of the user layer.",
        "send agent: Send a message to a run that you started.",
        "send caller: Send a message to the session that started you, while you go on working.",
        "schedule agent: Schedule an agent: each firing starts a new run, with no new call from you.",
        "edit schedule: Replace the given fields of a scheduled agent, for example its schedule or its prompt.",
        "pause schedule: Pause a scheduled agent: it does not run on its schedule until you resume it.",
        "resume schedule: Resume a paused scheduled agent: it runs on its schedule again.",
        "start schedule: Run a scheduled agent now, one time.",
        "cancel schedule: End a scheduled agent for good: you cannot resume it."
    ]

    @Test("only the operations that change nothing have the read-only mark, and none has a write verb")
    func theMarksAreCorrect() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let descriptors = harness.tool.operationTool.operationDescriptors

        #expect(descriptors.filter(\.isReadOnly).map(\.opString) == Self.readOnly)
        #expect(OperationMarkCheck.readOnlyOperationsWithWriteVerb(in: descriptors).isEmpty)
    }

    @Test("the first sentence of each other operation names its effect")
    func theFirstSentencesNameTheEffect() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let descriptors = harness.tool.operationTool.operationDescriptors

        #expect(OperationMarkCheck.operationsWithNoFirstSentence(in: descriptors).isEmpty)
        #expect(
            descriptors.filter { !$0.isReadOnly }.map { "\($0.opString): \($0.firstSentence)" } == Self.firstSentences)
    }
}
