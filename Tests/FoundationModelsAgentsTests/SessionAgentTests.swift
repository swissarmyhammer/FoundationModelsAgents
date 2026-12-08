import Testing

@testable import FoundationModelsAgents

/// Pins ``AgentCatalog/sessionAgent(named:)``: the one rule for the agent
/// that a host session or a firing of a schedule can start.
///
/// The default agent is never refused: it gives the definition of the
/// catalog, or `nil` for the built-in agent of the host. Another agent must
/// be in the catalog, on, and user-invocable.
@Suite("The agent of a session")
struct SessionAgentTests {
    /// The agent that is on and user-invocable.
    private static let onAgent = "on-agent"

    /// The agent that is off.
    private static let offAgent = "off-agent"

    /// The agent that is on, with `user-invocable: false`.
    private static let hiddenAgent = "hidden-agent"

    /// The agent that no layer gives.
    private static let unknownAgent = "nobody"

    /// The text of an agent file that is on, with the frontmatter lines
    /// `lines` added.
    ///
    /// - Parameters:
    ///   - name: The id of the agent.
    ///   - lines: The frontmatter lines to add after `description`.
    /// - Returns: The file text.
    private static func agentText(_ name: String, adding lines: [String] = []) -> String {
        AgentFolderFixture.agentText(name: name)
            .replacingOccurrences(
                of: "description: \(AgentFolderFixture.description)\n",
                with: "description: \(AgentFolderFixture.description)\n" + lines.map { "\($0)\n" }.joined())
    }

    /// Loads the catalog of a registry over `layers`, lowest precedence
    /// first.
    ///
    /// - Parameter layers: The layers.
    /// - Returns: The loaded catalog.
    /// - Throws: The error of the load.
    private static func catalog(of layers: [TemporaryLayer]) async throws -> AgentCatalog {
        let registry = AgentRegistry(layers: layers.map(\.userLayer))
        try await registry.load()
        return registry.catalog()
    }

    /// Loads the catalog of one layer that holds `files`.
    ///
    /// - Parameter files: The text of each file, by path in the layer.
    /// - Returns: The loaded catalog.
    /// - Throws: The error of the file system or of the load.
    private static func catalog(holding files: [String: String]) async throws -> AgentCatalog {
        let layer = try TemporaryLayer.make(holding: files)
        defer { try? layer.delete() }
        return try await catalog(of: [layer])
    }

    /// Gives the cause of the refusal of `id`.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - catalog: The catalog.
    /// - Returns: The cause, or `nil` when the check accepts the agent.
    private static func cause(of id: String, in catalog: AgentCatalog) -> SessionAgentRefusal.Cause? {
        do {
            _ = try catalog.sessionAgent(named: id)
            return nil
        } catch {
            return error.cause
        }
    }

    @Test("the default agent with no file gives nil, the built-in agent of the host")
    func defaultWithNoFileIsBuiltIn() async throws {
        let catalog = try await Self.catalog(holding: [:])

        #expect(try catalog.sessionAgent(named: AgentCatalog.defaultAgentID) == nil)
    }

    @Test("the default agent with a root AGENT.md gives that agent")
    func defaultWithFileIsTheFile() async throws {
        let catalog = try await Self.catalog(holding: [
            AgentDocumentPath.documentName: Self.agentText(AgentCatalog.defaultAgentID)
        ])

        #expect(try catalog.sessionAgent(named: AgentCatalog.defaultAgentID)?.id == AgentCatalog.defaultAgentID)
    }

    @Test("the default agent that is off gives nil, the built-in agent of the host")
    func offDefaultIsBuiltIn() async throws {
        let catalog = try await Self.catalog(holding: [
            AgentDocumentPath.documentName: Self.agentText(AgentCatalog.defaultAgentID, adding: ["enabled: false"])
        ])

        #expect(try catalog.sessionAgent(named: AgentCatalog.defaultAgentID) == nil)
    }

    @Test("an agent that is on and user-invocable gives its definition")
    func onAgentIsAccepted() async throws {
        let catalog = try await Self.catalog(holding: [AgentDocumentPath.of(Self.onAgent): Self.agentText(Self.onAgent)])

        #expect(try catalog.sessionAgent(named: Self.onAgent)?.id == Self.onAgent)
    }

    @Test("an unknown agent is refused as unknown")
    func unknownAgentIsRefused() async throws {
        let catalog = try await Self.catalog(holding: [:])

        #expect(Self.cause(of: Self.unknownAgent, in: catalog) == .unknown)
    }

    @Test("an agent with enabled: false in its own file stays in the catalog, and is refused as off")
    func agentOffInItsOwnFileIsRefused() async throws {
        let catalog = try await Self.catalog(holding: [
            AgentDocumentPath.of(Self.offAgent): Self.agentText(Self.offAgent, adding: ["enabled: false"])
        ])

        #expect(catalog.definition(named: Self.offAgent)?.isEnabled == false)
        #expect(Self.cause(of: Self.offAgent, in: catalog) == .off)
    }

    @Test("an agent that a nearer layer turns off stays in the catalog, and is refused as off")
    func agentOffByANearerLayerIsRefused() async throws {
        let far = try TemporaryLayer.make(holding: [AgentDocumentPath.of(Self.offAgent): Self.agentText(Self.offAgent)])
        let near = try TemporaryLayer.make(holding: [AgentDocumentPath.of(Self.offAgent): "---\nenabled: false\n---\n"])
        defer {
            try? far.delete()
            try? near.delete()
        }

        let catalog = try await Self.catalog(of: [far, near])

        #expect(catalog.definition(named: Self.offAgent)?.isEnabled == false)
        #expect(Self.cause(of: Self.offAgent, in: catalog) == .off)
    }

    @Test("an agent with user-invocable: false is refused as not user-invocable")
    func hiddenAgentIsRefused() async throws {
        let catalog = try await Self.catalog(holding: [
            AgentDocumentPath.of(Self.hiddenAgent): Self.agentText(Self.hiddenAgent, adding: ["user-invocable: false"])
        ])

        #expect(Self.cause(of: Self.hiddenAgent, in: catalog) == .notUserInvocable)
    }
}
