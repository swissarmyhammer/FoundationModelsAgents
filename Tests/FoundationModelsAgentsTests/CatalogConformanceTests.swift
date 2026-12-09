import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Operations
import Testing

/// Runs the conformance check of the catalog contract (D250, D251) on the
/// `agents` tool and the `agents` endpoint for the noun `agent`, and on the
/// `schedules` tool and the `schedules` endpoint for the noun `schedule`. It
/// also pins that each catalog operation of an agent gives the same result
/// on the two sides for the same input.
@Suite("Catalog conformance")
struct CatalogConformanceTests {
    // MARK: - The check of Extras

    /// The open problems of the noun `agent` that are work of other cards:
    /// the tool side of the tags column, and the tool side of the `filter`
    /// of the search (``KnownProblem/Card/toolSurface``).
    private static let knownAgentProblems: [KnownProblem] = [
        KnownProblem(text: "The operation edit agent has no parameter addTags.", card: KnownProblem.Card.toolSurface),
        KnownProblem(text: "The operation edit agent has no parameter removeTags.", card: KnownProblem.Card.toolSurface),
        KnownProblem(
            text: "The argument filter of Query.searchAgents has no parameter of the same name in search agents.",
            card: KnownProblem.Card.toolSurface)
    ]

    /// The open problems of the noun `schedule` that are work of other
    /// cards. The check reads the `schedules` tool (S5) against the
    /// `schedules` endpoint (S6). Each problem is the row of the noun
    /// `schedule` in the table of the catalog contract of Extras, which gives
    /// the noun no `layer` and no `diagnostics` column: the accepted design
    /// puts a schedule in the user or the project layer, thus `add schedule`,
    /// `addSchedule` and the item take `layer`, and a schedule file that did
    /// not load has its findings in `list diagnostics` and `diagnostics`.
    private static let knownScheduleProblems: [KnownProblem] = [
        KnownProblem(
            text: "The noun schedule states that diagnostics applies, but the catalog contract says that it does not apply.",
            card: KnownProblem.Card.scheduleDiagnosticsColumn),
        KnownProblem(
            text: "The operation add schedule has the parameter layer, which does not apply to the noun schedule.",
            card: KnownProblem.Card.scheduleLayerColumn),
        KnownProblem(
            text: "The field Mutation.addSchedule has the input field layer, which does not apply to the noun schedule.",
            card: KnownProblem.Card.scheduleLayerColumn),
        KnownProblem(
            text: "The item type Schedule has the field layer, which does not apply to the noun schedule.",
            card: KnownProblem.Card.scheduleLayerColumn),
        KnownProblem(text: "The operation edit schedule has no parameter addTags.", card: KnownProblem.Card.toolSurface),
        KnownProblem(text: "The operation edit schedule has no parameter removeTags.", card: KnownProblem.Card.toolSurface),
        KnownProblem(text: SchedulesGraphMutationTests.searchFilterProblem, card: KnownProblem.Card.toolSurface)
    ]

    /// The names that the article on the tool does not name yet, because
    /// they are work of other cards. None is open.
    private static let knownMissingArticleNames: [KnownProblem] = []

    /// Gives the problems of one noun.
    ///
    /// - Parameters:
    ///   - noun: The alias table of the noun.
    ///   - columns: The columns that apply to the noun.
    ///   - operations: The operations that the tool gives its own name. The
    ///     default has none.
    ///   - hostMakesKey: `true` when the add takes no `id`.
    /// - Returns: The problems.
    /// - Throws: The error of the harness, or of the endpoint.
    private static func problems(
        of noun: NounAliasTable, columns: Set<GraphQLCatalogColumn>, operations: [String: String] = [:], hostMakesKey: Bool = false
    ) async throws -> [String] {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        return await GraphQLCatalogConformance.problems(
            tool: harness.tool.operationTool, endpoint: try harness.runHarness.registry.agentsGraph(),
            rules: AgentsGraph.rules, noun: noun, columns: columns, operations: operations, hostMakesKey: hostMakesKey)
    }

    @Test("the noun agent conforms")
    func theAgentConforms() async throws {
        let problems = try await Self.problems(of: AgentsAliases.agent, columns: AgentsGraph.catalogColumns)

        KnownProblem.expect(problems, known: Self.knownAgentProblems)
    }

    @Test("the noun schedule of the schedules tool conforms")
    func theScheduleConforms() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let problems = await GraphQLCatalogConformance.problems(
            tool: fixture.harness.tool.operationTool, endpoint: fixture.graph, rules: SchedulesGraph.rules,
            noun: SchedulesAliases.schedule, columns: SchedulesGraph.catalogColumns)
        await fixture.tearDown()

        KnownProblem.expect(problems, known: Self.knownScheduleProblems)
    }

    // MARK: - The group check of Extras

    /// The open problems of the group `agents` and its tool that are work of
    /// other cards.
    private static let knownAgentGroupProblems: [KnownProblem] = []

    /// The open problems of the group `schedules` and its tool that are work
    /// of other cards.
    private static let knownScheduleGroupProblems: [KnownProblem] = []

    @Test("the group agents and the agents tool conform")
    func theAgentGroupConforms() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let group = try #require(harness.tool.graphQLGroups.first)

        let problems = await GraphQLCatalogGroupConformance.problems(
            group: group, tool: harness.tool.operationTool, noun: AgentsAliases.agent,
            columns: AgentsGraph.catalogColumns)

        KnownProblem.expect(problems, known: Self.knownAgentGroupProblems)
    }

    @Test("the group schedules and the schedules tool conform")
    func theScheduleGroupConforms() async throws {
        let fixture = try await SchedulesGraphFixture.make()
        let tool = try fixture.toolWithGroup()
        var problems: [String]?
        if let group = tool.graphQLGroups.first {
            problems = await GraphQLCatalogGroupConformance.problems(
                group: group, tool: tool.operationTool, noun: SchedulesAliases.schedule,
                columns: SchedulesGraph.catalogColumns)
        }
        await fixture.tearDown()

        KnownProblem.expect(try #require(problems), known: Self.knownScheduleGroupProblems)
    }

    @Test("the mutations of the endpoint are the catalog writes and the work verbs start, send and cancel")
    func theMutationsAreTheWritesAndTheWorkVerbs() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let schema = try buildSchema(source: try harness.runHarness.registry.agentsGraph().schema)
        let mutations = try #require(try schema.mutationType?.fields().keys)

        #expect(
            Set(mutations) == [
                "addAgent", "updateAgent", "trashAgent", "restoreAgent", "emptyTrash", "startAgent", "sendAgent",
                "cancelAgent"
            ])
    }

    // MARK: - The article

    @Test("the article on the tool names each operation, alias and code")
    func theArticleNamesEachName() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let path = "\(DocumentationTests.catalogPath)/DelegatingWithTheAgentsTool\(DocumentationTests.pageSuffix)"
        let article = try String(contentsOf: PackageRoot.directory.appendingPathComponent(path), encoding: .utf8)
        let operations = harness.tool.operationTool.operationDescriptors.map(\.opString)
        let aliases = AgentsAliases.endpointNouns.flatMap { noun in
            [noun.verbs, noun.parameters].flatMap(\.values)
                + [noun.rootFields, noun.arguments].flatMap(\.values).flatMap(\.values)
        }
        let names = operations + aliases.joined() + AgentDiagnostic.Code.allCases.map(\.rawValue) + AgentsGraphError.codes

        let missing = Set(names).filter { !article.contains("`\($0)`") }

        KnownProblem.expect(missing.sorted(), known: Self.knownMissingArticleNames)
    }

    // MARK: - The same result on the two sides

    /// The id of the agent of the write tests.
    private static let agent = "reviewer"

    /// A catalog write in its two forms.
    struct Write: Sendable, CustomTestStringConvertible {
        /// The op of the tool.
        let op: String

        /// The mutation of the endpoint, for example `addAgent`.
        let mutation: String

        /// The fields that the two sides get.
        let fields: [String: Map]

        /// The fields that only the mutation gets: `enabled`, which is the
        /// work of `enable agent` and `disable agent`.
        var mutationFields: [String: Map] = [:]

        /// The state of the agent before the write: `nil` for no agent.
        var isEnabledBefore: Bool? = true

        var testDescription: String {
            "\(op) \(fields.keys.sorted())"
        }
    }

    /// The text of the agent before and after a write of `content`.
    ///
    /// - Parameter description: The value of the `description` key.
    /// - Returns: The text of the file.
    private static func text(_ description: String) -> String {
        AgentFolderFixture.agentText(name: agent, description: description)
    }

    /// One or more writes for each write operation of the noun `agent`.
    private static let writes = [
        Write(
            op: "add agent", mutation: "addAgent",
            fields: [
                "id": .string(agent), "description": .string("Reviews."), "model": .string("flash"),
                "color": .string("green"), "background": .bool(true), "enabled": .bool(false),
                "body": .string("Review."), "layer": .string("PROJECT")
            ], isEnabledBefore: nil),
        Write(
            op: "add agent", mutation: "addAgent",
            fields: ["id": .string(agent), "content": .string(text("Reviews."))], isEnabledBefore: nil),
        Write(
            op: "edit agent", mutation: "updateAgent",
            fields: ["id": .string(agent), "description": .string("Reviews code."), "background": .bool(false)]),
        Write(
            op: "edit agent", mutation: "updateAgent",
            fields: ["id": .string(agent), "path": .string("notes.md"), "content": .string("Notes.")]),
        Write(
            op: "edit agent", mutation: "updateAgent", fields: ["id": .string(agent), "enabled": .bool(false)]),
        Write(op: "trash agent", mutation: "trashAgent", fields: ["id": .string(agent)]),
        Write(
            op: "enable agent", mutation: "updateAgent", fields: ["id": .string(agent)],
            mutationFields: ["enabled": .bool(true)], isEnabledBefore: false),
        Write(
            op: "disable agent", mutation: "updateAgent", fields: ["id": .string(agent)],
            mutationFields: ["enabled": .bool(false)])
    ]

    /// Two layers with one registry and one tool over them.
    private struct Side {
        /// The user layer and the project layer.
        let layers: [TemporaryLayer]

        /// The tool harness over the two layers.
        let harness: AgentsToolHarness

        /// Makes a side. The user layer holds the agent when the write needs
        /// one.
        ///
        /// - Parameter isEnabled: The state of the agent, or `nil` for no
        ///   agent.
        /// - Returns: The side. The test deletes it.
        /// - Throws: The error of the file system, or of the harness.
        static func make(isEnabled: Bool?) async throws -> Side {
            let files = isEnabled.map { isEnabled in
                [
                    AgentFolderFixture.documentPath(of: agent): text("An agent.")
                        .replacing("name: ", with: "enabled: \(isEnabled)\nname: ", maxReplacements: 1)
                ]
            }
            let user = try TemporaryLayer.make(holding: files ?? [:])
            let project = try TemporaryLayer.make(holding: [:])
            let registry = AgentRegistry(layers: [user.userLayer, project.layer], watch: false)
            return Side(layers: [user, project], harness: try await AgentsToolHarness.make(registry: registry))
        }

        /// The text of each file, by the position of its layer and its path.
        /// The trash id in a path of the Trash, which a trash makes new each
        /// time, is ``trashIDMark``.
        ///
        /// - Returns: The files.
        /// - Throws: The error of the file system.
        func files() throws -> [String: String] {
            var files: [String: String] = [:]
            for (index, layer) in layers.enumerated() {
                for path in try FileManager.default.subpathsOfDirectory(atPath: layer.root.path) {
                    let key = path.replacing(Side.trashID, with: Side.trashIDMark)
                    files["\(index)/\(key)"] = (try? layer.text(at: path)) ?? "folder"
                }
            }
            return files
        }

        /// A trash id in a path: a ULID, 26 digits of Crockford base 32.
        private static var trashID: Regex<Substring> {
            /[0-9A-HJKMNP-TV-Z]{26}/
        }

        /// The text in place of a trash id in a path.
        private static let trashIDMark = "<trash id>"

        /// Runs an operation with a JSON payload through
        /// `OperationTool.perform(_:)`, the path of a GraphQL resolver: each
        /// catalog operation of the noun `agent` is in GraphQL only.
        ///
        /// - Parameters:
        ///   - op: The op.
        ///   - fields: The other fields.
        /// - Returns: The answer, or the text of the refusal.
        /// - Throws: The error of the operation.
        func perform(_ op: String, _ fields: [String: Map]) async throws -> String {
            let payload = try JSONEncoder().encode(fields.merging(["op": .string(op)]) { _, op in op })
            return try await harness.perform(
                arguments: GeneratedContent(json: try #require(String(data: payload, encoding: .utf8))))
        }

        /// Runs a document on the endpoint.
        ///
        /// - Parameters:
        ///   - document: The document.
        ///   - variables: The variables. The default has none.
        /// - Returns: The response.
        /// - Throws: The fault of the endpoint.
        func run(_ document: String, variables: [String: Map] = [:]) async throws -> GraphQLReply {
            try await AgentsGraphFixture.run(
                document, variables: variables, on: try harness.runHarness.registry.agentsGraph())
        }

        /// Deletes the folders.
        func delete() {
            try? harness.delete()
            for layer in layers {
                try? layer.delete()
            }
        }
    }

    @Test("a write of the tool and the mutation with the same input make the same files", arguments: writes)
    func writesMakeTheSameFiles(write: Write) async throws {
        let tool = try await Side.make(isEnabled: write.isEnabledBefore)
        defer { tool.delete() }
        let endpoint = try await Side.make(isEnabled: write.isEnabledBefore)
        defer { endpoint.delete() }
        let before = try tool.files()
        let type = write.mutation.prefix(1).uppercased() + write.mutation.dropFirst()

        let answer = try await tool.perform(write.op, write.fields)
        let reply = try await endpoint.run(
            "mutation($input: \(type)Input!) { \(write.mutation)(input: $input) { id } }",
            variables: AgentsGraphMutationTests.input(write.fields.merging(write.mutationFields) { $1 }))

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try tool.files() != before, "\(answer)")
        #expect(try tool.files() == endpoint.files())
    }

    @Test("name of enable agent and disable agent is the id of the agent", arguments: [true, false])
    func nameOfASwitchIsTheID(isEnabled: Bool) async throws {
        let side = try await Side.make(isEnabled: !isEnabled)
        defer { side.delete() }

        _ = try await side.perform(isEnabled ? "enable agent" : "disable agent", ["name": .string(Self.agent)])
        let agent = try await side.run("{ agent(id: \"\(Self.agent)\") { name enabled } }").object("agent")

        #expect(agent["enabled"] as? Bool == isEnabled)
        #expect(agent["name"] as? String == Self.agent)
    }

    @Test("list agents, show agent and list diagnostics give the agents and the findings of the endpoint")
    func readsGiveTheSameItems() async throws {
        let side = try await Side.make(isEnabled: false)
        defer { side.delete() }

        let reply = try await side.run(
            """
            { agents { items { id description enabled } } agent(id: "\(Self.agent)") { id description path } \
            diagnostics { items { code severity message } } }
            """)
        let listed = try await side.perform("list agents", [:])
        let shown = try await side.perform("show agent", ["id": .string(Self.agent)])
        let findings = try await side.perform("list diagnostics", [:])

        let agents = try reply.pageItems("agents")
        let diagnostics = try reply.pageItems("diagnostics")
        #expect(agents.count == 1)
        #expect(!diagnostics.isEmpty)
        for key in ["id", "description"] {
            #expect(listed.contains(try #require(agents.first?[key] as? String)))
        }
        #expect(listed.contains("enabled: false"))
        for value in try reply.object("agent").values {
            #expect(shown.contains(try #require(value as? String)))
        }
        for value in diagnostics.flatMap(\.values) {
            #expect(findings.contains(try #require(value as? String)))
        }
    }
}
