/// A known field of the schedule frontmatter other than `enabled`: the type
/// that its value must have, and the property that holds it.
enum ScheduleFrontmatterField: Sendable {
    /// The key path of a property of `ScheduleFrontmatter` with a `Value?`.
    typealias Property<Value> = WritableKeyPath<ScheduleFrontmatter, Value?> & Sendable

    /// A text value.
    case text(Property<String>)
    /// A comma-separated text or a YAML list of text.
    case list(Property<[String]>)
    /// A whole number.
    case wholeNumber(Property<Int>)

    /// The `schedule` key: the one key that a schedule file must write.
    static let scheduleKey = "schedule"

    /// The free-text keys: the keys whose value the colon retry can put in
    /// quotes.
    static let colonRetryKeys = ["title", "scheduleText"]

    /// Each known field other than `enabled`, by its key as the file writes
    /// it.
    static let byKey: [String: ScheduleFrontmatterField] = [
        "title": .text(\.title),
        scheduleKey: .text(\.schedule),
        "scheduleText": .text(\.scheduleText),
        "timeZone": .text(\.timeZone),
        "agent": .text(\.agent),
        "until": .text(\.until),
        "count": .wholeNumber(\.count),
        "tags": .list(\.tags),
        "folder": .text(\.folder),
        ScheduleFieldChanges.machineKey: .text(\.machine),
        ScheduleFieldChanges.machineNameKey: .text(\.machineName),
        "notify": .text(\.notify)
    ]

    /// The type that the value of this field must have.
    var kind: AgentFrontmatterValueKind {
        switch self {
        case .text: .text
        case .list: .list
        case .wholeNumber: .wholeNumber
        }
    }
}
