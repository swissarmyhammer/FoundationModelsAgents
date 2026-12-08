import Foundation
@testable import FoundationModelsAgents
import Logging
import TelemetryTestSupport
import Testing
import ULID

/// Pins `ScheduleSessionStarter`: the shared steps of a firing that opens a
/// new root session through the host. The starter reads the agent from the
/// current catalog with the one rule of the agent of a session
/// (`AgentCatalog.sessionAgent(named:)`), refuses an unknown agent, an agent
/// that is off and an agent that is not user-invocable with their
/// correctives, gives the host the title and the folder of the firing, and
/// mails the result to the `notify` session when that session is open.
///
/// The host is a `RecordingSessionHost`: each run has its result at once,
/// thus no test waits.
@Suite("Schedule session starter")
struct ScheduleSessionStarterTests {
    /// The agent that is on.
    static let agent = "helper"

    /// The agent that is off.
    static let offAgent = "off-agent"

    /// The agent that is on, with `user-invocable: false`.
    static let hiddenAgent = "hidden-agent"

    /// The agent that no layer gives.
    static let unknownAgent = "nobody"

    /// The title of the schedule.
    static let title = "Daily report"

    /// The `notify` session of the schedules that name one.
    static let notify = ULID()

    /// The result of each run that the host opens.
    static let result = "The report is done."

    /// The refusal of a host that cannot open a session.
    static let refusal = "The host cannot open a session now."

    /// The parts of one test.
    struct Setup {
        /// The user layer that holds the agents and the schedule.
        let layer: TemporaryLayer

        /// The registry over the layer.
        let registry: AgentRegistry

        /// The schedule.
        let definition: ScheduleDefinition

        /// The host.
        let host: RecordingSessionHost

        /// The starter.
        let starter: ScheduleSessionStarter

        /// Starts the first firing of the schedule.
        ///
        /// - Returns: What the start did.
        func startFirst() async -> ScheduleFiringStart {
            await starter.start(definition, firing: 1)
        }
    }

    /// Gives the text of an agent file with one frontmatter line added
    /// after `name`.
    ///
    /// - Parameters:
    ///   - name: The id of the agent.
    ///   - line: The frontmatter line to add.
    /// - Returns: The file text.
    static func agentText(_ name: String, adding line: String) -> String {
        AgentFolderFixture.agentText(name: name)
            .replacingOccurrences(of: "name: \(name)\n", with: "name: \(name)\n\(line)\n")
    }

    /// Makes a starter over one user layer with the agent that is on, the
    /// agent that is off, the agent that is not user-invocable, and one
    /// schedule. The layer has no root `AGENT.md`.
    ///
    /// - Parameters:
    ///   - agent: The `agent` of the schedule, or `nil` for no `agent` key,
    ///     thus the default agent. The default is ``agent``.
    ///   - title: The `title` of the schedule, or `nil` for no `title` key.
    ///     The default is ``title``.
    ///   - notify: The `notify` session of the schedule, or `nil` for none.
    ///   - host: The host.
    /// - Returns: The setup. The test deletes its layer.
    /// - Throws: The error of the file system or of the load.
    static func makeSetup(
        agent: String? = agent, title: String? = title, notify: ULID? = nil,
        host: RecordingSessionHost = RecordingSessionHost(result: result)
    ) async throws -> Setup {
        let lines =
            [ScheduleFixture.scheduleLine]
            + [title.map { "title: \($0)" }, agent.map { "agent: \($0)" }, notify.map { "notify: \($0)" }]
            .compactMap(\.self)
        let layer = try TemporaryLayer.make(holding: [
            AgentDocumentPath.of(Self.agent): AgentFolderFixture.agentText(name: Self.agent),
            AgentDocumentPath.of(offAgent): agentText(offAgent, adding: "enabled: false"),
            AgentDocumentPath.of(hiddenAgent): agentText(hiddenAgent, adding: "user-invocable: false"),
            ScheduleFixture.documentPath(): ScheduleFixture.text(lines),
        ])
        let registry = AgentRegistry(layers: [layer.userLayer])
        try await registry.load()
        let definition = try #require(registry.scheduleCatalog().definition(named: ScheduleFixture.id))
        let starter = ScheduleSessionStarter(registry: registry, host: host)
        return Setup(layer: layer, registry: registry, definition: definition, host: host, starter: starter)
    }

    /// Gives the reason of a start that failed.
    ///
    /// - Parameter start: What the start did.
    /// - Returns: The reason, or `nil` when the run started.
    static func reason(of start: ScheduleFiringStart) -> String? {
        switch start {
        case .started: nil
        case .failed(let reason): reason
        }
    }

    /// Gives the run of a start that started.
    ///
    /// - Parameter start: What the start did.
    /// - Returns: The run, or `nil` when the start failed.
    static func run(of start: ScheduleFiringStart) -> ScheduleFiringRun? {
        switch start {
        case .started(let run): run
        case .failed: nil
        }
    }

    /// The header line of the mail of the first firing of the schedule.
    static var header: String {
        "Schedule \"\(title)\" (\(ScheduleFixture.id)), firing 1, agent \(agent):"
    }

    @Test("the host gets the schedule id, the agent, the prompt and the folder of the firing")
    func hostGetsTheRequest() async throws {
        let setup = try await Self.makeSetup()
        defer { try? setup.layer.delete() }

        _ = await setup.startFirst()

        let request = try #require(setup.host.requests.first)
        #expect(
            [request.schedule, request.agent?.id, request.prompt]
                == [ScheduleFixture.id, Self.agent, setup.definition.prompt] && request.folder == .newFolder)
    }

    @Test("the host gets the title of the schedule")
    func hostGetsTheTitle() async throws {
        let setup = try await Self.makeSetup()
        defer { try? setup.layer.delete() }

        _ = await setup.startFirst()

        #expect(setup.host.requests.map(\.title) == [Self.title])
    }

    @Test("the host gets the schedule id as the title of a schedule with no title")
    func hostGetsTheIDAsTitle() async throws {
        let setup = try await Self.makeSetup(title: nil)
        defer { try? setup.layer.delete() }

        _ = await setup.startFirst()

        #expect(setup.host.requests.map(\.title) == [ScheduleFixture.id])
    }

    @Test("a schedule of the default agent with no root AGENT.md fires with no agent, the built-in agent of the host")
    func builtInDefaultAgentFires() async throws {
        let setup = try await Self.makeSetup(agent: nil)
        defer { try? setup.layer.delete() }

        _ = try #require(Self.run(of: await setup.startFirst()))

        #expect(setup.host.requests.map { $0.agent?.id } == [nil])
    }

    @Test("the run of the firing is the run of the host, with its id and its result")
    func runIsTheRunOfTheHost() async throws {
        let setup = try await Self.makeSetup()
        defer { try? setup.layer.delete() }

        let run = try #require(Self.run(of: await setup.startFirst()))
        let result = await run.result()

        #expect(run.id == setup.host.runID && result == Self.result)
    }

    @Test("an unknown agent starts no run, with the unknown-agent corrective of the agents tool")
    func unknownAgentFails() async throws {
        let setup = try await Self.makeSetup(agent: Self.unknownAgent)
        defer { try? setup.layer.delete() }
        let available = setup.registry.catalog().userInvocable.map(\.id)

        let reason = Self.reason(of: await setup.startFirst())

        #expect(reason == AgentsToolText.unknownAgent(Self.unknownAgent, available: available))
    }

    @Test("an agent that is off starts no run, with the disabled-agent corrective of the agents tool")
    func disabledAgentFails() async throws {
        let setup = try await Self.makeSetup(agent: Self.offAgent)
        defer { try? setup.layer.delete() }
        let available = setup.registry.catalog().userInvocable.map(\.id)

        let reason = Self.reason(of: await setup.startFirst())

        #expect(reason == AgentsToolText.disabledAgent(Self.offAgent, available: available))
    }

    @Test("an agent that is not user-invocable starts no run, with the not-user-invocable corrective")
    func hiddenAgentFails() async throws {
        let setup = try await Self.makeSetup(agent: Self.hiddenAgent)
        defer { try? setup.layer.delete() }
        let available = setup.registry.catalog().userInvocable.map(\.id)

        let reason = Self.reason(of: await setup.startFirst())

        #expect(reason == AgentsToolText.notUserInvocableAgent(Self.hiddenAgent, available: available))
    }

    @Test("an agent that cannot start opens no session")
    func refusedAgentOpensNoSession() async throws {
        let setup = try await Self.makeSetup(agent: Self.offAgent)
        defer { try? setup.layer.delete() }

        _ = await setup.startFirst()

        #expect(setup.host.requests.isEmpty)
    }

    @Test("a start that the host refuses fails with the reason of the host")
    func hostRefusalFails() async throws {
        let setup = try await Self.makeSetup(host: RecordingSessionHost(result: Self.result, refusal: Self.refusal))
        defer { try? setup.layer.delete() }

        #expect(Self.reason(of: await setup.startFirst()) == Self.refusal)
    }

    @Test("an open notify session gets the result as mail, under the header line of the firing")
    func openNotifyGetsTheResult() async throws {
        let host = RecordingSessionHost(result: Self.result, openSessions: [Self.notify])
        let setup = try await Self.makeSetup(notify: Self.notify, host: host)
        defer { try? setup.layer.delete() }
        let run = try #require(Self.run(of: await setup.startFirst()))

        _ = await run.result()

        let delivered = RecordingSessionHost.Mail(
            text: "\(Self.header)\n\n\(Self.result)", session: Self.notify, isDelivered: true)
        #expect(host.mails == [delivered])
    }

    @Test("an open notify session gets the reason of a start that the host refused")
    func openNotifyGetsTheRefusal() async throws {
        let host = RecordingSessionHost(result: Self.result, refusal: Self.refusal, openSessions: [Self.notify])
        let setup = try await Self.makeSetup(notify: Self.notify, host: host)
        defer { try? setup.layer.delete() }

        _ = await setup.startFirst()

        let delivered = RecordingSessionHost.Mail(
            text: "\(Self.header)\n\n\(Self.refusal)", session: Self.notify, isDelivered: true)
        #expect(host.mails == [delivered])
    }

    @Test("a notify session that is not open writes one log record with the schedule, the firing and the session")
    func closedNotifyIsLogged() async throws {
        let forbidden = [ScheduleFixture.prompt.trimmingCharacters(in: .whitespacesAndNewlines), Self.result]
        let records = try await TelemetryCapture.run(forbidding: forbidden) { context in
            let setup = try await Self.makeSetup(notify: Self.notify)
            defer { try? setup.layer.delete() }
            let run = try #require(Self.run(of: await setup.startFirst()))
            _ = await run.result()
            return context.logRecords
        }

        let record = try ScheduleRunnerLogTests.record(AgentsTelemetry.LogMessage.scheduleNotifyClosed, in: records)
        let fields = [
            AgentsTelemetry.LogMetadataKey.scheduleID, AgentsTelemetry.LogMetadataKey.scheduleFiring,
            AgentsTelemetry.LogMetadataKey.sessionID,
        ].map { key in record.metadata[key].map { "\($0)" } }
        #expect(fields == [ScheduleFixture.id, "1", Self.notify.description])
    }

    @Test("a schedule with no notify session sends no mail")
    func noNotifySendsNoMail() async throws {
        let setup = try await Self.makeSetup()
        defer { try? setup.layer.delete() }
        let run = try #require(Self.run(of: await setup.startFirst()))

        _ = await run.result()

        #expect(setup.host.mails.isEmpty)
    }
}
