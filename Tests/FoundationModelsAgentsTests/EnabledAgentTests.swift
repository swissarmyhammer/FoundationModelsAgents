import FoundationModelsExtras
import Testing
import ULID

@testable import FoundationModelsAgents

/// Pins the `enabled` key of an agent file.
///
/// `enabled: false` turns an agent off: it stays in the catalog and in
/// `list agents`, with `enabled` false, but it cannot start, and it is not in
/// a search with `enabled:true` or in the slash commands. A value that is not
/// `true` or `false`
/// fails closed. FoundationModelsExtras reads the key
/// (`FrontmatterEnablement`). The scan of Agents applies it after its own
/// shadowing: the nearest copy wins, and when it is off, the agent is off.
@Suite("The enabled key of an agent")
struct EnabledAgentTests {
    /// The agent that stays on in each row.
    private static let onAgent = "on-agent"

    /// The agent that a row turns off.
    private static let offAgent = "off-agent"

    /// The description of each agent file.
    private static let description = "Checks the text."

    /// The text of an agent file on the `flash` slot.
    ///
    /// - Parameters:
    ///   - name: The id of the agent.
    ///   - enabled: The `enabled` line, or `nil` for no such key.
    /// - Returns: The file text.
    private static func agentFile(_ name: String, enabled: String? = nil) -> String {
        let enabledLine = enabled.map { "enabled: \($0)\n" } ?? ""
        return """
            ---
            name: \(name)
            description: \(description)
            model: flash
            \(enabledLine)---
            You check the text.
            """
    }

    /// Writes the file of the agent `name` into `layer`.
    ///
    /// - Parameters:
    ///   - name: The id of the agent.
    ///   - layer: The layer.
    ///   - enabled: The `enabled` value, or `nil` for no such key.
    /// - Throws: The error of the file system.
    private static func write(_ name: String, in layer: TemporaryLayer, enabled: String? = nil) throws {
        try layer.write(agentFile(name, enabled: enabled), at: AgentDocumentPath.of(name))
    }

    /// Loads a registry over `layers`, lowest precedence first.
    ///
    /// - Parameter layers: The layers.
    /// - Returns: The loaded catalog.
    /// - Throws: The error of the load.
    private static func catalog(of layers: [TemporaryLayer]) async throws -> AgentCatalog {
        let registry = AgentRegistry(layers: layers.map(\.layer))
        try await registry.load()
        return registry.catalog()
    }

    /// The diagnostics of `catalog` that name `agent`.
    ///
    /// - Parameters:
    ///   - catalog: The catalog.
    ///   - agent: The id of the agent.
    /// - Returns: The diagnostics of the agent.
    private static func diagnostics(of agent: String, in catalog: AgentCatalog) -> [AgentDiagnostic] {
        catalog.diagnostics.filter { $0.agent == agent }
    }

    @Test("enabled: false keeps the agent in the catalog, off, with one advisory that tells why")
    func disabledAgentIsInTheCatalog() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(Self.onAgent, in: layer)
        try Self.write(Self.offAgent, in: layer, enabled: "false")

        let catalog = try await Self.catalog(of: [layer])
        let diagnostics = Self.diagnostics(of: Self.offAgent, in: catalog)

        let definition = try #require(catalog.definition(named: Self.offAgent))
        #expect(catalog.definitions.map(\.id) == [Self.offAgent, Self.onAgent])
        #expect(catalog.listing.map(\.isEnabled) == [false, true])
        #expect(!definition.isModelVisible)
        #expect(!definition.isUserInvocable)
        #expect(diagnostics.map(\.severity) == [.advisory])
        #expect(diagnostics.map(\.message) == [AgentDefinitionRules.disabledMessage])
    }

    @Test("an unquoted colon in the description does not hide enabled: false")
    func colonRetryReadsTheKey() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try layer.write(
            "---\nname: \(Self.offAgent)\ndescription: Deploy: run the tests\nenabled: false\n---\nDeploy.\n",
            at: AgentDocumentPath.of(Self.offAgent))

        let catalog = try await Self.catalog(of: [layer])

        #expect(catalog.definition(named: Self.offAgent)?.isEnabled == false)
    }

    @Test("a default agent that is off is not the default agent of the catalog")
    func disabledDefaultAgent() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(AgentCatalog.defaultAgentID, in: layer, enabled: "false")

        let catalog = try await Self.catalog(of: [layer])

        #expect(catalog.definition(named: AgentCatalog.defaultAgentID)?.isEnabled == false)
        #expect(catalog.defaultAgent == nil)
    }

    @Test("enabled: true loads the agent, and the key is not an unknown key")
    func enabledTrueIsAKnownKey() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(Self.onAgent, in: layer, enabled: "true")

        let catalog = try await Self.catalog(of: [layer])

        #expect(catalog.definitions.map(\.id) == [Self.onAgent])
        #expect(Self.diagnostics(of: Self.onAgent, in: catalog).isEmpty)
    }

    @Test("an enabled value that is not true or false fails closed, with one warning", arguments: [#""false""#, "0", "[no]"])
    func invalidValueFailsClosed(value: String) async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(Self.offAgent, in: layer, enabled: value)

        let catalog = try await Self.catalog(of: [layer])
        let diagnostics = Self.diagnostics(of: Self.offAgent, in: catalog)

        #expect(catalog.definitions.map(\.isEnabled) == [false])
        #expect(diagnostics.map(\.severity) == [.warning])
        #expect(diagnostics.first?.message.contains(FrontmatterEnablement.key) == true)
    }

    @Test("a nearer stub with only enabled: false turns off the agent of a farther layer, with no decode noise")
    func nearerDisabledCopyWins() async throws {
        let far = try TemporaryLayer.makeEmpty()
        let near = try TemporaryLayer.makeEmpty()
        defer {
            try? far.delete()
            try? near.delete()
        }
        try Self.write(Self.offAgent, in: far)
        try near.write("---\nenabled: false\n---\n", at: AgentDocumentPath.of(Self.offAgent))

        let catalog = try await Self.catalog(of: [far, near])
        let diagnostics = Self.diagnostics(of: Self.offAgent, in: catalog)

        #expect(catalog.definitions.map(\.isEnabled) == [false])
        #expect(diagnostics.map(\.code) == [.disabledAgent, .hiddenCopy])
    }

    @Test("a nearer enabled copy wins over a farther disabled copy")
    func nearerEnabledCopyWins() async throws {
        let far = try TemporaryLayer.makeEmpty()
        let near = try TemporaryLayer.makeEmpty()
        defer {
            try? far.delete()
            try? near.delete()
        }
        try Self.write(Self.onAgent, in: far, enabled: "false")
        try Self.write(Self.onAgent, in: near)

        let catalog = try await Self.catalog(of: [far, near])

        #expect(catalog.definitions.map(\.id) == [Self.onAgent])
    }

    @Test("a disabled agent is in list agents as off, and not in the tool description or a search with enabled:true")
    func disabledAgentIsListedAsOff() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(Self.onAgent, in: layer)
        try Self.write(Self.offAgent, in: layer, enabled: "false")
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }

        let listed = try await harness.call("list agents")
        let found = try await harness.call("search agents", ["query": "enabled:true \(Self.description)"])

        #expect(!harness.tool.description.contains(Self.offAgent))
        #expect(listed.contains("- \(Self.offAgent) (enabled: false): \(Self.description)"))
        #expect(listed.contains("- \(Self.onAgent): \(Self.description)"))
        #expect(found.contains(Self.onAgent))
        #expect(!found.contains(Self.offAgent))
    }

    @Test("addSchedule and updateSchedule refuse a disabled agent with INVALID_SCHEDULE, and tell that it is off")
    func disabledAgentCannotBeScheduledByTheEndpoint() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(Self.onAgent, in: layer)
        try Self.write(Self.offAgent, in: layer, enabled: "false")
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }
        let graph = try harness.runHarness.registry.agentsGraph()
        let task = await harness.runner.schedule(
            AgentScheduleRequest(
                agent: Self.onAgent, prompt: "check the text", spec: .interval(seconds: 600), owner: nil))

        let added = try await AgentsGraphFixture.run(
            """
            mutation { addSchedule(input: { sessionId: "\(ULID())", schedule: "every 10 minutes", \
            prompt: "check the text", agent: "\(Self.offAgent)" }) { id } }
            """, on: graph)
        let updated = try await AgentsGraphFixture.run(
            "mutation { updateSchedule(input: { id: \"\(task.id)\", agent: \"\(Self.offAgent)\" }) { id } }", on: graph)

        for reply in [added, updated] {
            #expect(reply.codes == ["INVALID_SCHEDULE"], "\(reply.text)")
            #expect(reply.text.contains("The agent \(Self.offAgent) is off, and it cannot start."), "\(reply.text)")
        }
        #expect(await harness.runner.scheduler.allTasks() == [task])
    }

    @Test("start agent and schedule agent refuse a disabled agent, and tell how to enable it")
    func disabledAgentCannotStart() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(Self.onAgent, in: layer)
        try Self.write(Self.offAgent, in: layer, enabled: "false")
        let harness = try await AgentsToolHarness.make(registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }
        let refusal = AgentsToolText.disabledAgent(Self.offAgent, available: [Self.onAgent])

        let started = try await harness.call("start agent", ["name": Self.offAgent, "prompt": "check the text"])
        let scheduled = try await harness.call(
            "schedule agent", ["agent": Self.offAgent, "prompt": "check the text", "schedule": "every 10 minutes"])

        #expect(started == refusal)
        #expect(scheduled == refusal)
        #expect(refusal.contains("use the op \"enable agent\""))
        await #expect(throws: AgentRunnerError.disabledAgent(name: Self.offAgent)) {
            try await harness.runner.start(Self.offAgent, prompt: "check the text")
        }
        #expect(await harness.runner.runs.isEmpty)
    }

    @Test("a disabled agent is not a slash command")
    func disabledAgentIsNotASlashCommand() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        try Self.write(Self.onAgent, in: layer)
        try Self.write(Self.offAgent, in: layer, enabled: "false")
        let harness = try await AgentRunHarness.make(
            script: ScriptedAgentScript([]), registry: AgentRegistry(layers: [layer.layer]))
        defer { try? harness.delete() }

        let names = await harness.makeRunner().commands(workingDirectory: harness.workingDirectory).map(\.name)

        #expect(names == [Self.onAgent])
    }
}
