import ULID

/// The part of a firing that only the host can do: open a new root session,
/// and mail an open session.
///
/// ``ScheduleSessionStarter`` does each shared step of a firing: it reads the
/// agent from the current catalog, applies the folder rule, and sends the
/// `notify` mail. It calls the host only for these two steps.
public protocol ScheduleSessionHost: Sendable {
    /// Opens a new root session with the agent and the prompt of one firing,
    /// and starts its run.
    ///
    /// For ``ScheduleFiringFolder/newFolder``, the host makes a new empty
    /// folder for the schedule in its app container, and opens the session
    /// there.
    ///
    /// - Parameter request: The schedule id, the agent, the prompt and the
    ///   folder of the firing.
    /// - Returns: The run, with its id and its result, or why the host could
    ///   not open the session.
    func openRootSession(for request: ScheduleSessionRequest) async -> ScheduleFiringStart

    /// Sends mail to a session when that session is open.
    ///
    /// - Parameters:
    ///   - text: The text of the mail.
    ///   - session: The session that gets the mail.
    /// - Returns: `true` when the session was open and got the mail. `false`
    ///   when the session is not open, thus no mail was sent.
    func mail(_ text: String, toOpenSession session: ULID) async -> Bool
}

/// What the host gets to open the root session of one firing.
public struct ScheduleSessionRequest: Sendable {
    /// The id of the schedule.
    public let schedule: String

    /// The agent of the session, from the current catalog. It is on.
    public let agent: AgentDefinition

    /// The prompt of the firing: the body of the schedule file.
    public let prompt: String

    /// The folder of the session, from the folder rule
    /// (``ScheduleDefinition/firingFolder``).
    public let folder: ScheduleFiringFolder

    /// Makes the request of one firing.
    ///
    /// - Parameters:
    ///   - schedule: The id of the schedule.
    ///   - agent: The agent of the session.
    ///   - prompt: The prompt of the firing.
    ///   - folder: The folder of the session.
    public init(schedule: String, agent: AgentDefinition, prompt: String, folder: ScheduleFiringFolder) {
        self.schedule = schedule
        self.agent = agent
        self.prompt = prompt
        self.folder = folder
    }
}
