/// The fields of a `SCHEDULE.md` that a write of `ScheduleWriter` gives. A
/// field that is `nil` does not change.
struct ScheduleFileFields: Sendable, Equatable {
    /// The `title` key: the name to show.
    var title: String?

    /// The `schedule` key: a direct form of `AgentScheduleSpec`. The writer
    /// writes its normalized form.
    var schedule: String?

    /// The `scheduleText` key: the English text that a model read.
    var scheduleText: String?

    /// The `timeZone` key: the IANA name of a time zone.
    var timeZone: String?

    /// The `agent` key: the id of the agent of each firing.
    var agent: String?

    /// The `until` key: an ISO 8601 date and time. The writer writes it with
    /// the offset of the time zone of the schedule.
    var until: String?

    /// The `count` key: the most firings.
    var count: Int?

    /// The `enabled` key: `false` turns the schedule off.
    var enabled: Bool?

    /// The `tags` key: the tags of the schedule.
    var tags: [String]?

    /// The `folder` key: the folder of a firing of a schedule of the user
    /// layer.
    var folder: String?

    /// The `machine` key: the id of the one Mac that fires the schedule.
    var machine: String?

    /// The `machineName` key: the display name of the Mac of `machine`.
    var machineName: String?

    /// The `notify` key: the id of a session that gets the result as mail.
    var notify: String?

    /// The body: the prompt of each firing.
    var prompt: String?

    /// Sets `machine` and `machineName` to a Mac: its id, and its display
    /// name, or `nil` when no source names it.
    ///
    /// - Parameter target: The Mac.
    mutating func move(to target: ScheduleMachine) {
        machine = target.id
        machineName = target.name
    }
}
