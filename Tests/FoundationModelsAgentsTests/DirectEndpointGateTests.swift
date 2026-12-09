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

    /// Makes the context of a tool call of a model in a new session.
    ///
    /// - Returns: The context.
    private static func makeModelCall() -> ToolContext {
        let session = ULID()
        return ToolContext(
            sessionID: session, runPlane: RunPlane(workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: "graphql", op: "query",
            completionToken: ToolContext.makeCompletionToken(), isCancelled: { false })
    }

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
                try await ToolContext.$current.withValue(Self.makeModelCall()) { try await execute(document, nil) }
            case .unknown: try await execute(document, nil)
            }
        return try GraphQLReply(text)
    }

    @Test(
        "a direct mutation of an unknown caller gets UNKNOWN_CALLER and trashes nothing; each other origin trashes",
        arguments: Group.allCases, Origin.allCases)
    func unknownCallerIsRefusedOnTheDirectPath(group: Group, origin: Origin) async throws {
        let isTrashed: Bool
        let reply: GraphQLReply
        switch group {
        case .agents:
            let layer = try TemporaryLayer.make(
                holding: [AgentFolderFixture.documentPath(of: Self.agent): AgentFolderFixture.agentText(
                    name: Self.agent, description: "Reviews.")])
            defer { try? layer.delete() }
            let fixture = try await AgentsGraphFixture.make(layers: [layer.userLayer])
            reply = try await Self.run(
                #"mutation { trashAgent(input: { id: "\#(Self.agent)" }) { id } }"#, from: origin
            ) { document, viewer in
                try await fixture.graph.execute(query: document, variables: [:], operationName: nil, viewer: viewer)
            }
            isTrashed = !FileManager.default.fileExists(
                atPath: layer.root.appendingPathComponent(AgentFolderFixture.documentPath(of: Self.agent)).path)
        case .schedules:
            let fixture = try await SchedulesGraphFixture.make(holding: [ScheduleFixture.scheduleLine])
            reply = try await Self.run(
                #"mutation { trashSchedule(input: { id: "\#(ScheduleFixture.id)" }) { id } }"#, from: origin
            ) { document, viewer in
                try await fixture.graph.execute(query: document, variables: [:], operationName: nil, viewer: viewer)
            }
            isTrashed = !FileManager.default.fileExists(
                atPath: fixture.harness.user.root.appendingPathComponent(ScheduleFixture.documentPath()).path)
            await fixture.tearDown()
        }

        let isRefused = reply.codes == [GraphQLFieldDenial.unknownCallerCode]
        #expect(isRefused == (origin == .unknown), "\(reply.text)")
        #expect(isTrashed == (origin != .unknown), "\(reply.text)")
    }
}
