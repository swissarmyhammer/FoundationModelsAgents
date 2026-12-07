/// The first line of the mail of each firing: what fired, its id, the number
/// of the firing and the agent.
///
/// This is the one form of the line, for the scheduled task of a session and
/// for the schedule of the process. The raw value is the first word of the
/// line.
enum ScheduleMailHeader: String {
    /// A scheduled task of a session.
    case scheduledTask = "Scheduled task"

    /// A schedule of the process: a `SCHEDULE.md` file.
    case schedule = "Schedule"

    /// Gives the first line of the mail of one firing.
    ///
    /// - Parameters:
    ///   - name: The name to show.
    ///   - id: The id of what fired.
    ///   - number: The number of the firing.
    ///   - agent: The id of the agent of the firing.
    /// - Returns: The line, which ends with a colon.
    func line(name: String, id: String, firing number: Int, agent: String) -> String {
        "\(rawValue) \"\(name)\" (\(id)), firing \(number), agent \(agent):"
    }
}
