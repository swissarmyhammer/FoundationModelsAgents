import FoundationModelsExtras
import FoundationModelsSkills

/// The guides of the parameters of the `schedules` tool.
///
/// The schema of the tool has one field for each parameter name, thus each
/// operation that has a parameter uses the same constant, and each text is
/// true for each of them. The guides of the pages and the query are the
/// shared guides of the catalog (``AgentsToolGuides``).
enum SchedulesToolGuides {
    /// The guide of `id`.
    static let id =
        "The id of the schedule: the name of its folder, 1 to \(AgentDefinition.idCharacterLimit) characters of "
        + "a-z, 0-9 and '-'. add schedule makes the folder with this id."

    /// The guide of `schedule`.
    static let schedule =
        "When the schedule fires: a 5-field cron expression (0 9 * * 1-5), one ISO date and time "
        + "(2027-01-10T09:00:00Z), or an interval (every 10 minutes). The shortest interval is 1 minute. Put "
        + "the words of the person, for example weekdays at 9, in scheduleText."

    /// The guide of `scheduleText`.
    static let scheduleText = "Optional. The words of the person that the schedule comes from."

    /// The guide of `prompt`.
    static let prompt = "The full task of each firing. The agent sees only this text."

    /// The guide of `title`.
    static let title = "Optional. A short name to show."

    /// The guide of `agent`.
    static let agent = "Optional. The id of the agent of each firing. The default is the default agent."

    /// The guide of `until`.
    static let until = "Optional. An ISO date and time with a time zone, after which the schedule does not fire."

    /// The guide of `count`.
    static let count = "Optional. The most firings of the schedule on its Mac, 1 or more."

    /// The guide of `timeZone`.
    static let timeZone = "Optional. An IANA time zone, for example Europe/Paris. The default is the local time zone."

    /// The guide of `enabled`.
    static let enabled =
        "Optional. false pauses the schedule, and true enables it. An edit never enables a schedule by itself: "
        + "give true to enable a paused schedule."

    /// The guide of `tags`.
    static let tags =
        "The tags to add (add schedule, tag schedule) or to remove (untag schedule). Two tags are the same tag "
        + "when they differ only in case, spaces, hyphens or underscores."

    /// The guide of `folder`.
    static let folder =
        "Optional. For a schedule of the user layer, the absolute path of the folder that each firing starts in. "
        + "add schedule gives the folder of this session. A schedule of the project layer starts in its project "
        + "folder."

    /// The guide of `machine`.
    static let machine =
        "Optional. The Mac that fires the schedule: \"this\" for this Mac, or the id of a Mac of the query machines "
        + "of the group schedules. The tool writes the id and the name of that Mac. add schedule gives this Mac. Do "
        + "not give the name of a Mac."

    /// The guide of `notify`.
    static let notify = "Optional. The id of a session that also gets the result of each firing as mail."

    /// The guide of `layer`.
    static let layer =
        "Optional, for add schedule. user (the user folder, for all projects) or project (the .agents folder of "
        + "this project). The default is user."

    /// The guide of `removing`.
    static let removing =
        "Optional, for edit schedule. The keys to remove from the file: "
        + ScheduleFieldChanges.removableKeys.joined(separator: ", ")
        + ". schedule cannot be removed, nor a key that the same edit gives a value."

    /// The guide of `trashID`.
    static let trashID =
        "Optional, for restore schedule. The trash id of one copy in the Trash, from list schedules with the "
        + "filter is:trashed. Leave it out for the newest copy."

    /// The guide of `ids`.
    static let ids =
        "Optional, for empty trash. The schedules to delete for good: the id of a schedule deletes each of its "
        + "copies in the Trash, and a trash id one copy. Leave it out to delete each schedule in the Trash."

    /// The guide of `query`: the query syntax of the metadata registry.
    static let query = SearchQuery.syntaxSummary
}
