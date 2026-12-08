@testable import FoundationModelsAgents
import Testing

/// Pins the runners of a registry: the `agents` endpoint reads the agent
/// search of the first runner that the registry holds.
@Suite("Agent runner directory")
struct AgentRunnerDirectoryTests {
    @Test("a runner is in the runners of its registry when it is made")
    func madeRunnerIsRegistered() async throws {
        let harness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()

        #expect(harness.registry.runners.runners.contains { $0 === runner })
    }

    @Test("a stopped runner leaves the runners of its registry")
    func stoppedRunnerLeaves() async throws {
        let harness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? harness.delete() }
        let runner = harness.makeRunner()

        await runner.stop()

        #expect(!harness.registry.runners.runners.contains { $0 === runner })
    }
}
