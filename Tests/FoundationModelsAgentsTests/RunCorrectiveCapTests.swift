import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Synchronization
import Testing
import ULID

/// Pins that the session of a run gets the corrective cap of the host
/// (``AgentEnvironment/correctiveRetryCap``), in a new run and in a restored run, thus a run
/// follows the cap of its host, as a root session does.
@Suite("The corrective cap of a run")
struct RunCorrectiveCapTests {
    private static let agent = "capreader"
    private static let capToolName = "cap_probe"
    private static let firstPrompt = "corrective-cap-key"

    /// The cap of the environment of the tests: not the `nil` of the other tests, and not the
    /// old constant 2.
    private static let cap = 1

    /// The agent file: one agent that has the cap tool.
    private static let agentFiles = [
        AgentDocumentPath.of(agent): """
            ---
            name: \(agent)
            description: Reads the corrective cap of its session.
            tools: \(capToolName)
            ---

            You read the cap.
            """
    ]

    /// The caps that the tool read, in the order of the calls.
    final class CapRecord: Sendable {
        /// The caps.
        let caps = Mutex<[Int?]>([])
    }

    /// A tool whose body records the corrective cap of its own call (`ToolContext.correctiveRetryCap`).
    struct CapTool: Tool {
        /// The arguments of the tool: one text.
        @Generable
        struct Arguments {
            /// A text that the tool ignores.
            let text: String
        }

        /// The name of the tool.
        let name: String

        /// The description of the tool.
        let description = "A tool that reads the corrective cap of its session."

        /// The record of the caps.
        let record: CapRecord

        /// Records the cap of the call.
        ///
        /// - Parameter arguments: The arguments, which the tool ignores.
        /// - Returns: A short text.
        func call(arguments: Arguments) async throws -> String {
            let cap = ToolContext.current?.correctiveRetryCap
            record.caps.withLock { $0.append(cap) }
            return "The cap is read."
        }
    }

    /// The cap tool in a catalog.
    ///
    /// - Parameter record: The record of the caps.
    /// - Returns: The catalog.
    private static func tools(recordingIn record: CapRecord) -> ToolCatalog {
        var tools = ToolCatalog()
        tools.register(capToolName) { CapTool(name: capToolName, record: record) }
        return tools
    }

    /// The step that calls the cap tool.
    private static let capCall = ScriptedAgentStep.toolCall(name: capToolName, argumentsJSON: #"{"text": "x"}"#)

    @Test("the session of a new run gets the corrective cap of the environment")
    func newRunUsesTheHostCap() async throws {
        let record = CapRecord()
        let play = ScriptedAgentPlay(key: Self.firstPrompt, steps: [Self.capCall, .finalText("done")])
        try await AgentRunHarness.withLayer(
            holding: Self.agentFiles, plays: [play], tools: Self.tools(recordingIn: record)
        ) { harness in
            let runner = AgentRunner(
                registry: harness.registry, environment: harness.environment(correctiveRetryCap: Self.cap))
            _ = try await runner.start(Self.agent, prompt: Self.firstPrompt).result()
        }

        #expect(record.caps.withLock { $0 } == [Self.cap])
    }

    @Test("the session of a restored run gets the corrective cap of the environment")
    func restoredRunUsesTheHostCap() async throws {
        let record = CapRecord()
        let play = ScriptedAgentPlay(
            key: Self.firstPrompt, steps: [.finalText("first"), Self.capCall, .finalText("restored text")])
        try await AgentRunHarness.withLayer(
            holding: Self.agentFiles, plays: [play], tools: Self.tools(recordingIn: record)
        ) { harness in
            let original = try await harness.makeRunner().start(Self.agent, prompt: Self.firstPrompt)
            _ = try await original.result()
            let runner = AgentRunner(
                registry: harness.registry, environment: harness.environment(correctiveRetryCap: Self.cap))
            let child = RecordedChild(
                sessionID: original.id, agentID: Self.agent, agentName: nil, parentSessionId: ULID(),
                parentToolCallId: "corrective-cap-token", ended: nil, firstPrompt: Self.firstPrompt)
            _ = try await runner.restore(child).result()
        }

        #expect(record.caps.withLock { $0 } == [Self.cap])
    }
}
