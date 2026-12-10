import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Synchronization
import Testing
import ULID

/// Pins that the session of a run sends its person notices to the sink of the host
/// (``AgentEnvironment/personNoticeSink``), in a new run and in a restored run, thus the person
/// sees the change of a model in a run as in a root session.
@Suite("The person notices of a run")
struct RunPersonNoticeTests {
    private static let agent = "notifier"
    private static let noticeToolName = "notice_probe"
    private static let firstPrompt = "person-notice-key"

    /// The agent file: one agent that has the notice tool.
    private static let agentFiles = [
        AgentDocumentPath.of(agent): """
            ---
            name: \(agent)
            description: Posts a notice for the person.
            tools: \(noticeToolName)
            ---

            You post a notice.
            """
    ]

    /// A sink that records each notice that it gets.
    final class RecordingSink: PersonNoticeSink {
        /// The notices, in the order of the posts.
        let notices = Mutex<[PersonNotice]>([])

        func post(_ notice: PersonNotice) {
            notices.withLock { $0.append(notice) }
        }
    }

    /// A tool whose body posts one notice to the sink of its own call (`ToolContext.personNoticeSink`).
    struct NoticeTool: Tool {
        /// The arguments of the tool: one text.
        @Generable
        struct Arguments {
            /// The id of the item of the notice.
            let text: String
        }

        /// The name of the tool.
        let name: String

        /// The description of the tool.
        let description = "A tool that posts a notice for the person."

        /// Posts a notice of a change of the item `text`.
        ///
        /// - Parameter arguments: The id of the item.
        /// - Returns: A short text.
        func call(arguments: Arguments) async throws -> String {
            ToolContext.current?.personNoticeSink.post(
                PersonNotice(noun: "agent", itemID: arguments.text, itemName: arguments.text, kind: .changed))
            return "The notice is posted."
        }
    }

    /// The notice tool in a catalog.
    private static var tools: ToolCatalog {
        var tools = ToolCatalog()
        tools.register(noticeToolName) { NoticeTool(name: noticeToolName) }
        return tools
    }

    /// The step that calls the notice tool for the item `item`.
    ///
    /// - Parameter item: The id of the item.
    /// - Returns: The step.
    private static func noticeCall(_ item: String) -> ScriptedAgentStep {
        .toolCall(name: noticeToolName, argumentsJSON: #"{"text": "\#(item)"}"#)
    }

    @Test("the session of a new run sends its notices to the sink of the host")
    func newRunUsesTheHostSink() async throws {
        let sink = RecordingSink()
        let play = ScriptedAgentPlay(key: Self.firstPrompt, steps: [Self.noticeCall("new"), .finalText("done")])
        try await AgentRunHarness.withLayer(holding: Self.agentFiles, plays: [play], tools: Self.tools) { harness in
            let runner = AgentRunner(
                registry: harness.registry, environment: harness.environment(personNoticeSink: sink))
            _ = try await runner.start(Self.agent, prompt: Self.firstPrompt).result()
        }

        #expect(sink.notices.withLock { $0.map(\.itemID) } == ["new"])
    }

    @Test("the session of a restored run sends its notices to the sink of the host")
    func restoredRunUsesTheHostSink() async throws {
        let sink = RecordingSink()
        let play = ScriptedAgentPlay(
            key: Self.firstPrompt,
            steps: [.finalText("first"), Self.noticeCall("restored"), .finalText("restored text")])
        try await AgentRunHarness.withLayer(holding: Self.agentFiles, plays: [play], tools: Self.tools) { harness in
            let original = try await harness.makeRunner().start(Self.agent, prompt: Self.firstPrompt)
            _ = try await original.result()
            let runner = AgentRunner(
                registry: harness.registry, environment: harness.environment(personNoticeSink: sink))
            let child = RecordedChild(
                sessionID: original.id, agentID: Self.agent, agentName: nil, parentSessionId: ULID(),
                parentToolCallId: "person-notice-token", ended: nil, firstPrompt: Self.firstPrompt)
            _ = try await runner.restore(child).result()
        }

        #expect(sink.notices.withLock { $0.map(\.itemID) } == ["restored"])
    }
}
