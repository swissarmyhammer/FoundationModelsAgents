import Logging

/// The ``ScheduleFiringStarter`` of a host: each firing opens a new root
/// session through a ``ScheduleSessionHost``.
///
/// The starter does each step that all hosts share. It reads the agent of the
/// schedule from the current catalog of the registry with the one rule for
/// the agent of a session (``AgentCatalog/sessionAgent(named:)``): an
/// unknown agent, an agent that is off and an agent that is not
/// user-invocable start no run, with the corrective of the refusal. The
/// default agent always fires: with no such agent in the catalog, the host
/// uses its built-in default agent. The starter gives the session the title
/// of the schedule, or its id, and applies the folder rule
/// (``ScheduleDefinition/firingFolder``). Then the host opens the session. When the schedule has a `notify` session, the
/// starter mails it the result of the run, or the reason that no run started,
/// under one header line with the title, the id, the firing number and the
/// agent. The host sends the mail only when that session is open.
public struct ScheduleSessionStarter: ScheduleFiringStarter {
    /// The registry whose current catalog gives the agent of each firing.
    private let registry: AgentRegistry

    /// The host that opens each root session and sends each mail.
    private let host: any ScheduleSessionHost

    /// The logger of the `notify` mails that found no open session.
    private let logger = Logger(label: AgentsTelemetry.logLabel)

    /// Makes the starter.
    ///
    /// - Parameters:
    ///   - registry: The registry whose current catalog gives the agent of
    ///     each firing.
    ///   - host: The host that opens each root session and sends each mail.
    public init(registry: AgentRegistry, host: any ScheduleSessionHost) {
        self.registry = registry
        self.host = host
    }

    /// Starts the run of one firing in a new root session.
    ///
    /// The run that the starter gives is the run of the host, with the same
    /// id. Its result is the result of the host, and the read of that result
    /// also sends the `notify` mail. Thus the one reader of the result, the
    /// scheduler, sends the mail one time, when the run ended.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - number: The number of the firing on this machine, from 1.
    /// - Returns: The run, or why no run started.
    public func start(_ definition: ScheduleDefinition, firing number: Int) async -> ScheduleFiringStart {
        let start = await openSession(of: definition)
        switch start {
        case .started(let run):
            return .started(
                ScheduleFiringRun(id: run.id) {
                    let result = await run.result()
                    await notify(definition, firing: number, of: result)
                    return result
                })
        case .failed(let reason):
            await notify(definition, firing: number, of: reason)
            return start
        }
    }

    /// Reads the agent of the schedule from the current catalog, and asks
    /// the host to open the root session of the firing.
    ///
    /// The starter reads the current catalog at each firing, thus a reload
    /// changes the next firing.
    ///
    /// - Parameter definition: The schedule.
    /// - Returns: The run of the host, or why no run started.
    private func openSession(of definition: ScheduleDefinition) async -> ScheduleFiringStart {
        let agent: AgentDefinition?
        do {
            agent = try registry.catalog().sessionAgent(named: definition.agent)
        } catch {
            return .failed(error.reason)
        }
        let request = ScheduleSessionRequest(
            schedule: definition.id, title: definition.title ?? definition.id, agent: agent, prompt: definition.prompt,
            folder: definition.firingFolder)
        return await host.openRootSession(for: request)
    }

    /// Mails the result of one firing to the `notify` session of the
    /// schedule, under the header line of the firing. A schedule with no
    /// `notify` session sends no mail. A `notify` session that is not open
    /// gets no mail, and the starter writes one log record with the schedule
    /// id, the firing number and the session id: never the result.
    ///
    /// - Parameters:
    ///   - definition: The schedule.
    ///   - number: The number of the firing.
    ///   - result: The result of the run, or the reason that no run started.
    private func notify(_ definition: ScheduleDefinition, firing number: Int, of result: String) async {
        guard let session = definition.notify else {
            return
        }
        let header = ScheduleMailHeader.schedule.line(
            name: definition.title ?? definition.id, id: definition.id, firing: number, agent: definition.agent)
        let isDelivered = await host.mail("\(header)\n\n\(result)", toOpenSession: session)
        guard !isDelivered else {
            return
        }
        logger.info(
            "\(AgentsTelemetry.LogMessage.scheduleNotifyClosed)",
            metadata: [
                AgentsTelemetry.LogMetadataKey.scheduleID: .string(definition.id),
                AgentsTelemetry.LogMetadataKey.scheduleFiring: .stringConvertible(number),
                AgentsTelemetry.LogMetadataKey.sessionID: .string(session.description),
            ])
    }
}
