import FoundationModelsSkills

/// The metadata of one scheduled agent for the filter of `list schedules`
/// and of the query `schedules` (``AgentsPaging``), with the task, for a
/// list that shows the tasks of its page.
///
/// The keys have the names of the fields of a `Schedule` of the endpoint, thus
/// `agent:code-reviewer` and `state:paused` test a schedule. A plain word of a
/// filter tests the title and the prompt.
struct AgentScheduleSearchEntry: SearchableMetadata {
    /// The key of the agent of each firing.
    private static let agentKey = "agent"

    /// The key of the schedule text.
    private static let scheduleKey = "schedule"

    /// The key of the time zone.
    private static let timeZoneKey = "timeZone"

    /// The key of the state.
    private static let stateKey = "state"

    /// The key that tells if the schedule fires.
    private static let enabledKey = "enabled"

    /// The task.
    let task: AgentScheduledTask

    /// The id of the task.
    let id: String

    /// The title and the prompt, the text of a plain word.
    private let text: String

    /// The fields of the task.
    let searchMetadata: SearchMetadata

    /// Makes the entry of a task.
    ///
    /// - Parameter task: The task.
    init(_ task: AgentScheduledTask) {
        self.task = task
        id = task.id.description
        text = [task.name, task.prompt].joined(separator: "\n")
        searchMetadata = SearchMetadata([
            SearchMetadata.Key.name: .text(task.name),
            SearchMetadata.Key.created: .date(task.created),
            Self.agentKey: .text(task.agent),
            Self.scheduleKey: .text(task.schedule),
            Self.timeZoneKey: .text(task.timeZoneIdentifier),
            Self.stateKey: .text(task.state.rawValue),
            Self.enabledKey: .bool(task.state == .active)
        ])
    }

    /// Gives the title and the prompt of the task.
    ///
    /// - Returns: The text of the entry.
    func renderBlock() -> String {
        text
    }
}
