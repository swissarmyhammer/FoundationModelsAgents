import Foundation
import FoundationModels
import FoundationModelsSkills
import Operations
import Testing

@testable import FoundationModelsAgents

/// Pins the schema of the `agents` tool.
///
/// The schema is the fused schema of the operations. The `name` field is a
/// plain string: `start agent` checks the name against the live catalog when
/// the call runs. Thus an agent that a reload adds can start in a session that
/// is already running.
@Suite("Agents tool schema")
struct AgentsToolSchemaTests {
    // MARK: - Constants

    /// The op strings of the operations, in tool order.
    private static let opStrings = [
        "list agents", "show agent", "search agents", "start agent", "check agent", "cancel agent",
        "add agent", "edit agent", "trash agent", "restore agent", "empty trash", "enable agent", "disable agent",
        "tag agent", "untag agent", "list diagnostics", "send agent", "send caller",
        "schedule agent", "list schedules", "show schedule", "edit schedule", "pause schedule", "resume schedule",
        "start schedule", "cancel schedule"
    ]

    /// The op strings of a tool with the messaging grant, in tool order.
    private static let messageOpStrings = ["send agent", "send caller"]

    /// The name of the field that holds an agent name.
    static let nameFieldName = "name"

    /// The model-visible agents of the fixture library, in catalog order.
    private static let visibleNames = ["code-reviewer", "internal-helper", "lead", "test-writer"]

    /// The guide text of the `layer` field of the write operations, word for
    /// word. It tells the layer that each operation writes with no `layer`.
    private static let layerGuide =
        "Optional. The layer: user (the user folder, for all projects) or project (the .agents folder of this "
        + "project). Leave it out and add agent writes user, edit agent and trash agent write the highest layer "
        + "that holds the agent, project before user, and restore agent and empty trash read the Trash of each layer."

    /// The last sentence of the guide of `query`, word for word: the key that
    /// keeps only the agents that can start.
    private static let startableQuerySentence = "enabled:true keeps only the agents that you can start."

    /// The fixture agent with `disable-model-invocation: true`.
    private static let modelHiddenName = "release-manager"

    // MARK: - The operations

    @Test("the schema of the tool is the fusion of the Operations runtime")
    func theSchemaIsTheFusionOfTheOperations() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys

        let fused = try SchemaFusion.fuse(harness.tool.operationTool.operations, name: "agents")

        #expect(try encoder.encode(harness.tool.parameters) == encoder.encode(fused))
    }

    @Test func theToolIsNamedAgents() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        #expect(harness.tool.name == "agents")
    }

    @Test func theSchemaHoldsEachOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let opProperty = try Self.property(named: OperationKeys.opFieldName, in: harness.tool.parameters)

        #expect(opProperty["enum"] as? [String] == Self.opStrings)
    }

    @Test func eachOperationDeclaresItsParameters() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let parameters = Dictionary(
            uniqueKeysWithValues: harness.tool.operationTool.operations.lazy.map { operation in
                (operation.opString, operation.parameters.map { "\($0.name)\($0.required ? "" : "?")" })
            })

        #expect(
            parameters == [
                "list agents": ["filter?", "limit?", "cursor?"],
                "show agent": ["id"],
                "search agents": ["query", "limit?", "cursor?"],
                "start agent": ["name", "prompt", "workingDirectory?"],
                "check agent": ["id?"],
                "cancel agent": ["id"],
                "add agent": [
                    "id", "name?", "description?", "model?", "color?", "background?", "enabled?", "body?",
                    "content?", "layer?"
                ],
                "edit agent": [
                    "id", "name?", "description?", "model?", "color?", "background?", "enabled?", "body?",
                    "content?", "path?", "layer?"
                ],
                "trash agent": ["id", "layer?"],
                "restore agent": ["id", "trashID?", "layer?"],
                "empty trash": ["ids?", "layer?"],
                "enable agent": ["id"],
                "disable agent": ["id"],
                "tag agent": ["id", "tags"],
                "untag agent": ["id", "tags"],
                "list diagnostics": ["limit?", "cursor?"],
                "send agent": ["id", "message"],
                "send caller": ["message"],
                "schedule agent": ["schedule", "prompt", "agent?", "until?", "count?", "title?", "timeZone?", "sessionId?"],
                "list schedules": ["sessionId?", "filter?", "limit?", "cursor?"],
                "show schedule": ["id"],
                "edit schedule": [
                    "id", "schedule?", "prompt?", "agent?", "until?", "count?", "title?", "timeZone?", "enabled?"
                ],
                "pause schedule": ["id"],
                "resume schedule": ["id"],
                "start schedule": ["id"],
                "cancel schedule": ["id"]
            ])
    }

    @Test func theSchemaHoldsTheOpFieldAndEachParameter() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let properties = try Self.properties(in: harness.tool.parameters)

        #expect(
            Set(properties.keys)
                == [
                    OperationKeys.opFieldName, "filter", "query", "limit", "cursor", "name", "prompt", "workingDirectory", "id",
                    "message", "schedule", "agent", "until", "count", "title", "timeZone", "sessionId", "enabled",
                    "description", "model", "color", "background", "body", "content", "path", "layer", "trashID", "ids",
                    "tags"
                ])
    }

    @Test("the layer field tells the default layer of each write operation")
    func theLayerFieldTellsTheDefaultLayers() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let layerProperty = try Self.property(named: "layer", in: harness.tool.parameters)

        #expect(layerProperty["description"] as? String == Self.layerGuide)
    }

    @Test(
        "a guide of several lines is in the schema",
        arguments: [
            ("workingDirectory", "A relative path starts from your working folder."),
            ("schedule", "The shortest schedule is 1 minute.")
        ])
    func aGuideOfSeveralLinesIsInTheSchema(name: String, sentence: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let property = try Self.property(named: name, in: harness.tool.parameters)

        #expect((property["description"] as? String)?.hasSuffix(sentence) == true, "\(property)")
    }

    @Test("each query field has the text of the metadata registry", arguments: ["query", "filter"])
    func theQueryFieldsHaveTheTextOfTheRegistry(name: String) async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let property = try Self.property(named: name, in: harness.tool.parameters)

        #expect((property["description"] as? String)?.hasPrefix(SearchQuery.syntaxSummary) == true)
    }

    @Test("the guide of the query field tells that enabled:true keeps only the agents that can start")
    func theQueryFieldTellsTheStartableKey() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let property = try Self.property(named: "query", in: harness.tool.parameters)

        #expect((property["description"] as? String)?.hasSuffix(Self.startableQuerySentence) == true, "\(property)")
    }

    @Test("the guide of the one enabled field names add agent, edit agent and edit schedule")
    func theEnabledFieldNamesEachUse() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let property = try Self.property(named: "enabled", in: harness.tool.parameters)
        let guide = try #require(property["description"] as? String)

        #expect(guide.contains("For add agent, false makes a disabled agent, and the default is true"))
        #expect(guide.contains("For edit agent, false disables the agent, and true enables it"))
        #expect(guide.contains("For edit schedule, false pauses"))
    }

    @Test("the guide of the one sessionId field says that only list schedules takes a different session")
    func theSessionIDFieldNamesEachUse() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let property = try Self.property(named: "sessionId", in: harness.tool.parameters)
        let guide = try #require(property["description"] as? String)

        #expect(guide.contains("Only list schedules takes the id of a different session"))
    }

    @Test("the guide of the one id field names an agent, a run and a scheduled agent")
    func theIDFieldNamesEachUse() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let idProperty = try Self.property(named: "id", in: harness.tool.parameters)
        let guide = try #require(idProperty["description"] as? String)

        #expect(guide.contains("the id of the agent"))
        #expect(guide.contains("the id of the run"))
        #expect(guide.contains("the id of the scheduled agent"))
    }

    // MARK: - The name field

    @Test("the guide of the one name field names its use in start agent, add agent and edit agent")
    func theNameFieldNamesEachUse() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let nameProperty = try Self.property(named: Self.nameFieldName, in: harness.tool.parameters)
        let guide = try #require(nameProperty["description"] as? String)

        #expect(guide.contains("the name of the agent to start"))
        #expect(guide.contains("For add agent and edit agent, optional: the name to show"))
    }

    @Test("with agents in the catalog, the name field is a plain string, so an agent that a reload adds can start")
    func theNameFieldIsAPlainString() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let nameProperty = try Self.property(named: Self.nameFieldName, in: harness.tool.parameters)

        #expect(nameProperty["enum"] == nil)
        #expect(nameProperty["type"] as? String == "string")
    }

    @Test func withNoAgentTheNameFieldIsAPlainString() async throws {
        let (harness, layer) = try await AgentsToolHarness.makeEmpty()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        let nameProperty = try Self.property(named: Self.nameFieldName, in: harness.tool.parameters)

        #expect(nameProperty["enum"] == nil, "an empty enum accepts no value, thus the name stays a plain string")
        #expect(nameProperty["type"] as? String == "string")
    }

    // MARK: - The messaging grant

    @Test func theMessagingSchemaHoldsOnlyTheMessageOps() async throws {
        let harness = try await AgentsToolHarness.make(grant: .messagingOnly)
        defer { try? harness.delete() }

        let opProperty = try Self.property(named: OperationKeys.opFieldName, in: harness.tool.parameters)
        let properties = try Self.properties(in: harness.tool.parameters)

        #expect(opProperty["enum"] as? [String] == Self.messageOpStrings)
        #expect(Set(properties.keys) == [OperationKeys.opFieldName, "id", "message"])
    }

    @Test func theMessagingDescriptionNamesNoAgentAndNoStart() async throws {
        let harness = try await AgentsToolHarness.make(grant: .messagingOnly)
        defer { try? harness.delete() }

        let description = harness.tool.description

        #expect(!description.isEmpty)
        #expect(!description.contains("start agent"))
        for name in Self.visibleNames + [Self.modelHiddenName] {
            #expect(!description.contains(name), "the description names the agent \(name)")
        }
    }

    @Test func theMessagingToolNeedsNoLoadedCatalog() async throws {
        let runHarness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? runHarness.delete() }
        let runner = AgentRunner(
            registry: AgentRegistry(stack: FixtureLibrary.stack()), environment: runHarness.environment)
        let context = AgentsToolContext(
            runner: runner, allowedNames: nil, parent: nil, callerLink: nil, grant: .messagingOnly)

        let tool = try await AgentsTool.make(context: context)

        #expect(tool.operationTool.operations.map(\.opString) == Self.messageOpStrings)
    }

    // MARK: - Support

    /// Reads the top-level properties of `schema` from its JSON form.
    ///
    /// - Parameter schema: The fused schema of the tool.
    /// - Returns: Each property schema, by name.
    /// - Throws: An encode error, or a `#require` failure when the JSON has
    ///   no `properties` object.
    private static func properties(in schema: GenerationSchema) throws -> [String: Any] {
        let data = try JSONEncoder().encode(schema)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(root["properties"] as? [String: Any])
    }

    /// Reads one property schema of `schema`.
    ///
    /// - Parameters:
    ///   - name: The property name.
    ///   - schema: The fused schema of the tool.
    /// - Returns: The JSON object of the property.
    /// - Throws: A `#require` failure when the schema has no such property.
    static func property(named name: String, in schema: GenerationSchema) throws -> [String: Any] {
        try #require(try properties(in: schema)[name] as? [String: Any])
    }
}
