import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import Synchronization
import Testing

/// Pins that the `ToolContext` of a tool call in the session of a run gives the working directory
/// of that run (`ToolContext.workingDirectory`), and not the folder of the session that started
/// it. A tool of the run, for example `addSchedule` through `graphql`, then uses the folder of
/// the run.
@Suite("The folder in the tool context of a run")
struct RunToolContextFolderTests {
    private static let agent = "folder-reader"
    private static let folderToolName = "folder_probe"
    private static let firstPrompt = "tool-context-folder-key"

    /// The agent file: one agent that has the folder tool.
    private static let agentFiles = [
        AgentDocumentPath.of(agent): """
            ---
            name: \(agent)
            description: Reads the folder of its call.
            tools: \(folderToolName)
            ---

            You read your folder.
            """
    ]

    /// The folders that the tool saw, one for each call.
    private static let seen = Mutex<[String?]>([])

    /// A tool whose body records the working directory of its own call.
    struct FolderTool: Tool {
        /// The arguments of the tool: none that matter.
        @Generable
        struct Arguments {
            /// A text that the tool does not read.
            let text: String
        }

        /// The name of the tool.
        let name: String

        /// The description of the tool.
        let description = "A tool that reads the folder of its call."

        /// Records the working directory of the call.
        ///
        /// - Parameter arguments: Not read.
        /// - Returns: A short text.
        func call(arguments: Arguments) async throws -> String {
            let folder = ToolContext.current?.workingDirectory?.standardizedFileURL.path
            RunToolContextFolderTests.seen.withLock { $0.append(folder) }
            return "The folder is read."
        }
    }

    /// The folder tool in a catalog.
    private static var tools: ToolCatalog {
        var tools = ToolCatalog()
        tools.register(folderToolName) { FolderTool(name: folderToolName) }
        return tools
    }

    @Test("a tool call in the session of a run gives the folder of the run, not the folder of the host")
    func runToolGetsTheFolderOfTheRun() async throws {
        Self.seen.withLock { $0 = [] }
        let runFolder = try TemporaryLayer.makeEmpty()
        defer { try? runFolder.delete() }
        let play = ScriptedAgentPlay(
            key: Self.firstPrompt,
            steps: [.toolCall(name: Self.folderToolName, argumentsJSON: #"{"text": "x"}"#), .finalText("done")])

        let hostFolder = try await AgentRunHarness.withLayer(
            holding: Self.agentFiles, plays: [play], tools: Self.tools
        ) { harness in
            let runner = harness.makeRunner()
            _ = try await runner.start(Self.agent, prompt: Self.firstPrompt, workingDirectory: runFolder.root)
                .result()
            return harness.workingDirectory.standardizedFileURL.path
        }
        let seen = Self.seen.withLock { $0 }

        #expect(seen == [runFolder.root.standardizedFileURL.path], "host folder: \(hostFolder)")
    }
}
