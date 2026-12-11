import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import GraphQL
import Testing
import ULID

/// Tests of the gate of a direct call of the `agents` and the `schedules`
/// endpoint: a host that calls `execute` outside the composed endpoint.
///
/// A group resolver does not see the viewer, thus the gate of Extras
/// (`GraphQLGate.check(..., refusesUnknownCaller: true)`) makes the
/// refusal. Each endpoint runs that gate in `execute`, so a mutation of a
/// call with no viewer and no `ToolContext` gets `UNKNOWN_CALLER`, and its
/// resolver does no work.
@Suite("The gate of a direct call of an endpoint")
struct DirectEndpointGateTests {
    /// The origin of a direct call.
    enum Origin: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// A person: the call has a viewer.
        case person

        /// The model of a root session: the call runs in a `ToolContext`.
        case rootModel

        /// A child agent run: the call runs in the `ToolContext` of the
        /// session of the run.
        case childRun

        /// No viewer and no `ToolContext`.
        case unknown

        var testDescription: String {
            rawValue
        }
    }

    /// An endpoint of the package.
    enum Group: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// The `agents` endpoint.
        case agents

        /// The `schedules` endpoint.
        case schedules

        var testDescription: String {
            rawValue
        }
    }

    /// The id of the agent that the agents fixture holds.
    private static let agent = "reviewer"


    /// Runs `document` from `origin` with `execute`.
    ///
    /// - Parameters:
    ///   - document: The document.
    ///   - origin: The origin of the call.
    ///   - execute: The `execute` of the endpoint, with the viewer.
    /// - Returns: The parsed response.
    /// - Throws: The fault of the endpoint.
    private static func run(
        _ document: String, from origin: Origin,
        _ execute: @Sendable (String, GraphQLViewer?) async throws -> String
    ) async throws -> GraphQLReply {
        let text: String =
            switch origin {
            case .person: try await execute(document, GraphQLViewer(clientId: "phone"))
            case .rootModel, .childRun:
                try await ToolContext.$current.withValue(ToolContext.testModelCall()) {
                    try await execute(document, nil)
                }
            case .unknown: try await execute(document, nil)
            }
        return try GraphQLReply(text)
    }

    /// The trash mutation of the item of a group.
    ///
    /// - Parameter group: The group.
    /// - Returns: The document.
    private static func trashDocument(of group: Group) -> String {
        switch group {
        case .agents: #"mutation { trashAgent(input: { id: "\#(Self.agent)" }) { id } }"#
        case .schedules: #"mutation { trashSchedule(input: { id: "\#(ScheduleFixture.id)" }) { id } }"#
        }
    }

    /// Runs a document from an origin on the endpoint of a group that holds
    /// one item, and tells if the item went to the Trash.
    ///
    /// - Parameters:
    ///   - document: The document.
    ///   - group: The group.
    ///   - origin: The origin of the call.
    /// - Returns: The response, and `true` when the file of the item is gone.
    /// - Throws: The error of a fixture, or the fault of the endpoint.
    private static func attempt(
        _ document: String, on group: Group, from origin: Origin
    ) async throws -> (reply: GraphQLReply, isTrashed: Bool) {
        switch group {
        case .agents:
            let layer = try TemporaryLayer.make(
                holding: [AgentFolderFixture.documentPath(of: Self.agent): AgentFolderFixture.agentText(
                    name: Self.agent, description: "Reviews.")])
            defer { try? layer.delete() }
            let fixture = try await AgentsGraphFixture.make(layers: [layer.userLayer])
            let reply = try await Self.run(document, from: origin) { document, viewer in
                try await fixture.graph.execute(query: document, variables: [:], operationName: nil, viewer: viewer)
            }
            let file = layer.root.appendingPathComponent(AgentFolderFixture.documentPath(of: Self.agent))
            return (reply, !FileManager.default.fileExists(atPath: file.path))
        case .schedules:
            let fixture = try await SchedulesGraphFixture.make(holding: [ScheduleFixture.scheduleLine])
            let reply = try await Self.run(document, from: origin) { document, viewer in
                try await fixture.graph.execute(query: document, variables: [:], operationName: nil, viewer: viewer)
            }
            let file = fixture.harness.user.root.appendingPathComponent(ScheduleFixture.documentPath())
            let isTrashed = !FileManager.default.fileExists(atPath: file.path)
            await fixture.tearDown()
            return (reply, isTrashed)
        }
    }

    @Test(
        "a direct mutation of an unknown caller gets UNKNOWN_CALLER and trashes nothing; each other origin trashes",
        arguments: Group.allCases, Origin.allCases)
    func unknownCallerIsRefusedOnTheDirectPath(group: Group, origin: Origin) async throws {
        let (reply, isTrashed) = try await Self.attempt(Self.trashDocument(of: group), on: group, from: origin)

        let isRefused = reply.codes == [GraphQLFieldDenial.unknownCallerCode]
        #expect(isRefused == (origin == .unknown), "\(reply.text)")
        #expect(isTrashed == (origin != .unknown), "\(reply.text)")
    }

    /// A document that the gate denies, with the origin of its call and the
    /// code of the denial.
    enum Denied: String, CaseIterable, Sendable, CustomTestStringConvertible {
        /// A trash mutation with no closing brace, from a person.
        case doesNotParse

        /// A trash mutation with one more root field that does not exist,
        /// from a person.
        case doesNotValidate

        /// A trash mutation from an unknown caller.
        case unknownCaller

        var testDescription: String {
            rawValue
        }

        /// The code of the denial.
        var code: String {
            switch self {
            case .doesNotParse: "GRAPHQL_PARSE_FAILED"
            case .doesNotValidate: "GRAPHQL_VALIDATION_FAILED"
            case .unknownCaller: GraphQLFieldDenial.unknownCallerCode
            }
        }

        /// The origin of the call.
        var origin: Origin {
            self == .unknownCaller ? .unknown : .person
        }

        /// The document of a group.
        ///
        /// - Parameter group: The group.
        /// - Returns: The document.
        func document(of group: Group) -> String {
            let trash = DirectEndpointGateTests.trashDocument(of: group)
            switch self {
            case .doesNotParse: return String(trash.dropLast())
            case .doesNotValidate: return String(trash.dropLast()) + " noSuchField }"
            case .unknownCaller: return trash
            }
        }
    }

    @Test("each endpoint gives the gate the schema that runs its documents", arguments: Group.allCases)
    func endpointGivesItsExecutableSchema(group: Group) async throws {
        switch group {
        case .agents:
            let fixture = try await AgentsGraphFixture.make(layers: [])
            #expect(fixture.graph.executableSchema != nil)
        case .schedules:
            let fixture = try await SchedulesGraphFixture.make(holding: [ScheduleFixture.scheduleLine])
            let hasSchema = fixture.graph.executableSchema != nil
            await fixture.tearDown()
            #expect(hasSchema)
        }
    }

    @Test(
        "a document that the gate denies reaches no resolver: the denial is final",
        arguments: Group.allCases, Denied.allCases)
    func deniedDocumentReachesNoResolver(group: Group, denied: Denied) async throws {
        let (reply, isTrashed) = try await Self.attempt(denied.document(of: group), on: group, from: denied.origin)

        #expect(reply.codes == [denied.code], "\(reply.text)")
        #expect(!isTrashed, "\(reply.text)")
    }
}
