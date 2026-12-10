import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import GraphQL
import Synchronization
import Testing
import ULID

/// Tests of the field marks of the endpoints `agents` and `schedules`.
///
/// Each root field has a mark with the operations of its tool that do its
/// work, thus the gate gives each field the facts that its operations
/// declare. A mutation field with no mark goes to the check of an unresolved
/// field, which sees each fact: then a plain edit of a person waits for the
/// judge model.
@Suite("The field marks of the groups")
struct GroupFieldMarksTests {
    /// An endpoint of the package, with the tool of its noun.
    enum Group: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// The endpoint `agents` and the `agents` tool.
        case agents

        /// The endpoint `schedules` and the `schedules` tool.
        case schedules

        var testDescription: String {
            rawValue
        }
    }

    /// Gives a value of the endpoint and the tool of a group, and then
    /// removes them.
    ///
    /// - Parameters:
    ///   - group: The group.
    ///   - body: Reads the endpoint and the tool.
    /// - Returns: The value of `body`.
    /// - Throws: The error of the fixture.
    private static func read<Value>(
        _ group: Group, _ body: (any GraphQLEndpoint, any OperationDescribing) -> Value
    ) async throws -> Value {
        switch group {
        case .agents:
            let harness = try await AgentsToolHarness.make()
            defer { try? harness.delete() }
            return body(try harness.runHarness.registry.agentsGraph(), harness.tool.operationTool)
        case .schedules:
            let fixture = try await SchedulesGraphFixture.make()
            let value = body(fixture.graph, fixture.harness.tool.operationTool)
            await fixture.tearDown()
            return value
        }
    }

    /// Gives the marks of the endpoint of a group.
    ///
    /// - Parameter group: The group.
    /// - Returns: The marks.
    /// - Throws: The error of the fixture.
    private static func marks(of group: Group) async throws -> GraphQLFieldMarks {
        try await read(group) { endpoint, _ in endpoint.fieldMarks }
    }

    /// The ends of the problems of Extras' operation check that tell of a
    /// root field with no mark, or of an endpoint with no table of marks.
    private static let unmarkedProblemEnds = ["has no mark.", "has no table of field marks."]

    @Test("Extras' check of the marks finds no root field with no mark", arguments: Group.allCases)
    func noRootFieldIsUnmarked(group: Group) async throws {
        let problems = try await Self.read(group) { endpoint, tool in
            GraphQLCatalogConformance.operationFieldProblems(tool: tool, endpoint: endpoint)
        }

        #expect(problems.filter { problem in Self.unmarkedProblemEnds.contains { problem.hasSuffix($0) } } == [])
    }

    @Test("each operation that a mark names is in the field view of the tool", arguments: Group.allCases)
    func eachMarkedOperationIsInTheFieldView(group: Group) async throws {
        let notInFieldView = try await Self.read(group) { endpoint, tool in
            let marked = endpoint.fieldMarks.coordinates.flatMap { coordinate in
                endpoint.fieldMarks[coordinate]?.operations.map(\.op) ?? []
            }
            return Set(marked).subtracting(tool.fieldOperationDescriptors.map(\.opString))
        }

        #expect(notInFieldView == [])
    }

    @Test(
        "a plain edit (enable, tag, rename) has the fact change and no other fact",
        arguments: [(Group.agents, "Mutation.updateAgent"), (Group.schedules, "Mutation.updateSchedule")])
    func plainEditOnlyChanges(group: Group, coordinate: String) async throws {
        let marks = try await Self.marks(of: group)

        #expect(Set(marks[coordinate]?.operations.flatMap(\.facts) ?? []) == [.change])
    }

    @Test(
        "update does the work of edit, enable, disable, tag and untag of its noun",
        arguments: [
            (Group.agents, "Mutation.updateAgent", AgentsAliases.agent.singular),
            (Group.schedules, "Mutation.updateSchedule", SchedulesAliases.schedule.singular)
        ])
    func updateHasEachEditOperation(group: Group, coordinate: String, noun: String) async throws {
        let marks = try await Self.marks(of: group)

        #expect(
            Set(marks[coordinate]?.operations.map(\.op) ?? [])
                == Set(["edit", "enable", "disable", "tag", "untag"].map { verb in "\(verb) \(noun)" }))
    }

    @Test(
        "a field that gives content has its read operation",
        arguments: [
            (Group.agents, "Query.agent", "show agent"),
            (Group.agents, "Query.agents", "list agents"),
            (Group.agents, "Query.searchAgents", "search agents"),
            (Group.agents, "Query.diagnostics", "list diagnostics"),
            (Group.agents, "Query.agentRun", "check agent"),
            (Group.agents, "Query.agentRuns", "check agent"),
            (Group.schedules, "Query.schedule", "show schedule"),
            (Group.schedules, "Query.schedules", "list schedules"),
            (Group.schedules, "Query.searchSchedules", "search schedules"),
            (Group.schedules, "Query.diagnostics", "list diagnostics"),
            (Group.schedules, "Query.machines", "list schedules")
        ])
    func contentFieldHasItsReadOperation(group: Group, coordinate: String, op: String) async throws {
        let marks = try await Self.marks(of: group)

        #expect(marks[coordinate]?.operation?.op == op)
    }

    @Test("machines is a second field of list schedules: schedules stays the field of that operation")
    func machinesIsASecondFieldOfListSchedules() async throws {
        let marks = try await Self.marks(of: .schedules)

        #expect(marks["Query.machines"]?.isOperationField == false)
        #expect(marks["Query.schedules"]?.isOperationField == true)
        #expect(marks["Query.schedules"]?.operation?.op == "list schedules")
    }

    @Test(
        "a work verb has the facts that its operation declares",
        arguments: [
            (Group.agents, "Mutation.startAgent", [OperationFact.delegate]),
            (Group.agents, "Mutation.sendAgent", [OperationFact.delegate]),
            (Group.agents, "Mutation.emptyTrash", [OperationFact.delete]),
            (Group.schedules, "Mutation.startSchedule", [OperationFact.delegate]),
            (Group.schedules, "Mutation.emptyTrash", [OperationFact.delete])
        ])
    func workVerbHasItsFacts(group: Group, coordinate: String, facts: [OperationFact]) async throws {
        let marks = try await Self.marks(of: group)

        #expect(marks[coordinate]?.operation?.facts == facts)
    }

    @Test(
        "the feed and the cursor have a mark with no operation",
        arguments: [
            (Group.agents, "Subscription.changes"), (Group.agents, "Query.cursor"),
            (Group.schedules, "Subscription.changes"), (Group.schedules, "Query.cursor")
        ])
    func feedAndCursorReadWithNoOperation(group: Group, coordinate: String) async throws {
        let marks = try await Self.marks(of: group)

        #expect(marks[coordinate]?.operations == [])
    }

    // MARK: - The gate

    /// A check of the gate that records how it gets each field, and lets
    /// each field run.
    private final class RecordingCheck: GraphQLFieldCheck {
        /// How the check got each field, in the order of the checks: with
        /// its operations, or as a field with no operation.
        let events = Mutex<[Event]>([])

        /// How the check got one field.
        enum Event: Equatable {
            /// With the operations of its mark.
            case withOperations

            /// As a field with no operation.
            case unresolved
        }

        func check(_ work: GraphQLFieldWork) async -> GraphQLFieldDenial? {
            events.withLock { $0.append(.withOperations) }
            return nil
        }

        func checkUnresolved(_ work: GraphQLUnresolvedFieldWork) async -> GraphQLFieldDenial? {
            events.withLock { $0.append(.unresolved) }
            return nil
        }
    }

    @Test(
        "a person's plain edit passes the gate: it is not an unmarked mutation",
        arguments: [
            (Group.agents, #"mutation { updateAgent(input: { id: "reviewer", enabled: false }) { id } }"#),
            (Group.schedules, #"mutation { updateSchedule(input: { id: "nightly", enabled: false }) { id } }"#)
        ])
    func plainEditPassesTheGate(group: Group, document: String) async throws {
        let endpoint = try await Self.read(group) { endpoint, _ in endpoint }

        let denial = await GraphQLGate.testCheck(document, endpoint: endpoint, viewer: GraphQLViewer(clientId: "phone"))

        #expect(denial == nil)
    }

    @Test("a person's query of the Macs passes the gate")
    func machinesQueryPassesTheGate() async throws {
        let endpoint = try await Self.read(.schedules) { endpoint, _ in endpoint }

        let denial = await GraphQLGate.testCheck(
            "{ machines { id name isThisMac lastSeen } }", endpoint: endpoint, viewer: GraphQLViewer(clientId: "phone"))

        #expect(denial == nil)
    }

    // MARK: - What a model may change

    /// Gives a value of the catalog group of a group, and then removes the
    /// fixture.
    ///
    /// - Parameters:
    ///   - group: The group.
    ///   - body: Reads the catalog group.
    /// - Returns: The value of `body`.
    /// - Throws: The error of the fixture, or a failed requirement when the
    ///   tool gives no group.
    private static func readCatalogGroup<Value>(
        _ group: Group, _ body: (GraphQLCatalogGroup) -> Value
    ) async throws -> Value {
        switch group {
        case .agents:
            let harness = try await AgentsToolHarness.make()
            defer { try? harness.delete() }
            return body(try #require(harness.tool.graphQLGroups.first))
        case .schedules:
            let fixture = try await SchedulesGraphFixture.make()
            let catalogGroup = try fixture.toolWithGroup().graphQLGroups.first
            await fixture.tearDown()
            return body(try #require(catalogGroup))
        }
    }

    @Test(
        "a model and a child run can select each mutation, as before: no mark is person only or parent only",
        arguments: Group.allCases)
    func eachMutationIsOpenToAModelAndAChildRun(group: Group) async throws {
        let restricted = try await Self.read(group) { endpoint, _ in
            endpoint.fieldMarks.coordinates.filter { coordinate in
                guard coordinate.hasPrefix("Mutation."), let mark = endpoint.fieldMarks[coordinate] else {
                    return false
                }
                return mark.personOnly || mark.parentOnly
            }
        }
        let lines = try await Self.readCatalogGroup(group) { catalogGroup in
            GraphQLCatalogGroupConformance.modelChanges(of: catalogGroup)
        }
        // The coordinator copies the report of each group into its table of what a model may change, from the
        // output of the test run.
        // swiftlint:disable:next no_direct_standard_out_logs
        print("modelChanges(of: \(group.rawValue)):\n" + lines.joined(separator: "\n"))

        #expect(restricted == [])
        #expect(!lines.isEmpty)
    }

    // MARK: - The origin of a call

    /// The origin of a call through the gate of a host that refuses an
    /// unknown caller.
    enum Origin: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// A person: the call has a viewer.
        case person

        /// The model of a root session: the call runs in a `ToolContext`.
        case rootModel

        /// A child agent run.
        case childRun

        /// No viewer, no `ToolContext`, and no child run.
        case unknown

        var testDescription: String {
            rawValue
        }
    }

    /// The trash mutation of a group: a write that the gate must refuse for
    /// an unknown caller before a resolver runs.
    ///
    /// - Parameter group: The group.
    /// - Returns: The document.
    private static func trashDocument(of group: Group) -> String {
        switch group {
        case .agents: #"mutation { trashAgent(input: { id: "reviewer" }) { id } }"#
        case .schedules: #"mutation { trashSchedule(input: { id: "nightly" }) { id } }"#
        }
    }


    @Test(
        "the gate of a host refuses a mutation of an unknown caller with UNKNOWN_CALLER, and only that origin",
        arguments: Group.allCases, Origin.allCases)
    func unknownCallerIsRefused(group: Group, origin: Origin) async throws {
        let endpoint = try await Self.read(group) { endpoint, _ in endpoint }
        let document = Self.trashDocument(of: group)
        let check = { (viewer: GraphQLViewer?, isChildRun: Bool) in
            await GraphQLGate.check(
                query: document, variables: [:], operationName: nil, endpoint: endpoint,
                schema: GraphQLGateSchema(endpoint: endpoint), viewer: viewer,
                checks: [], isChildRun: isChildRun, refusesUnknownCaller: true, nameHints: [:])
        }

        let denial: GraphQLFieldDenial? =
            switch origin {
            case .person: await check(GraphQLViewer(clientId: "phone"), false)
            case .rootModel:
                await ToolContext.$current.withValue(ToolContext.testModelCall()) { await check(nil, false) }
            case .childRun: await check(nil, true)
            case .unknown: await check(nil, false)
            }

        let isUnknownCaller = denial?.code == GraphQLFieldDenial.unknownCallerCode
        #expect(isUnknownCaller == (origin == .unknown), "\(String(describing: denial))")
        #expect((denial == nil) == (origin != .unknown), "\(String(describing: denial))")
    }

    @Test("the gate gives a person's plain edit of an agent to the check with its operations, not as unresolved")
    func gateGivesPlainEditItsOperations() async throws {
        let check = RecordingCheck()
        let document = #"mutation { updateAgent(input: { id: "reviewer", enabled: false }) { id } }"#
        let endpoint = try await Self.read(.agents) { endpoint, _ in endpoint }

        _ = await GraphQLGate.testCheck(
            document, endpoint: endpoint, viewer: GraphQLViewer(clientId: "phone"), checks: [check])

        #expect(check.events.withLock { $0 } == [.withOperations])
    }
}
