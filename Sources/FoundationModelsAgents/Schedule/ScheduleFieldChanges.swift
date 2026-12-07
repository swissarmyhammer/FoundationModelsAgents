import Foundation
import FoundationModelsExtras
import Yams

/// Turns the fields of a write of `ScheduleWriter` into the key changes of
/// `ScheduleFileText`.
///
/// Each text is written in double quotes, thus each text reads back as the
/// same string. `schedule` is written in its normalized form, and `until`
/// with the offset of the time zone of the schedule. A value that the
/// schedule rules refuse is written as it is: the read of the new file then
/// gives the finding.
enum ScheduleFieldChanges {
    /// The keys of a new file, in their order.
    private static let keyOrder = [
        "title", ScheduleFrontmatterField.scheduleKey, "scheduleText", "timeZone", "agent", untilKey, "count",
        FrontmatterEnablement.key, "tags", "folder", "machine", "notify"
    ]

    /// The `until` key.
    private static let untilKey = "until"

    /// Each text key that is written as it is given, with its field.
    private static let textKeys: [(key: String, value: KeyPath<ScheduleFileFields, String?>)] = [
        ("title", \.title), ("scheduleText", \.scheduleText), ("timeZone", \.timeZone), ("agent", \.agent),
        ("folder", \.folder), ("machine", \.machine), ("notify", \.notify)
    ]

    /// Gives the key changes of the fields of a write.
    ///
    /// - Parameters:
    ///   - fields: The fields of the write.
    ///   - timeZone: The time zone that a new `schedule` or `until` is read
    ///     in.
    ///   - now: The current time.
    ///   - current: The read of the current file, or `nil` for a new file.
    ///     An `enabled` value that is the state of the file gives no change.
    /// - Returns: The changes, in the key order of a new file.
    /// - Throws: `refusedSchedule` or `untilNotLater`.
    static func changes(
        of fields: ScheduleFileFields, timeZone: TimeZone, now: Date, current: ScheduleFileRead?
    ) throws(ScheduleWriterError) -> [ScheduleKeyChange] {
        var values: [String: Node] = [:]
        for (key, value) in textKeys {
            if let given = fields[keyPath: value] {
                values[key] = text(given)
            }
        }
        if let schedule = fields.schedule {
            values[ScheduleFrontmatterField.scheduleKey] = text(try normalized(schedule: schedule, in: timeZone, at: now))
        }
        if let until = fields.until {
            values[untilKey] = text(try normalized(until: until, in: timeZone, at: now))
        }
        values["count"] = fields.count.map { Node(String($0), Tag(.int)) }
        values["tags"] = fields.tags.map(list)
        if let enabled = fields.enabled, current?.frontmatter?.enablement != (enabled ? .enabled : .disabled) {
            values[FrontmatterEnablement.key] = flag(enabled)
        }
        return keyOrder.compactMap { key in values[key].map { ScheduleKeyChange(key: key, value: $0) } }
    }

    /// Refuses a key that an edit cannot remove.
    ///
    /// - Parameters:
    ///   - keys: The keys to remove.
    ///   - changed: The keys that the same edit gives a value for.
    /// - Throws: `cannotRemove` for `schedule`, for a key that is not a key
    ///   of a schedule file, and for a key in `changed`.
    static func checkRemovable(_ keys: Set<String>, besides changed: Set<String>) throws(ScheduleWriterError) {
        for key in keys.sorted() {
            guard key != ScheduleFrontmatterField.scheduleKey else {
                throw .cannotRemove(key: key, reason: "a schedule must have it; give a new value in place of it")
            }
            guard keyOrder.contains(key) else {
                let names = keyOrder.map { "'\($0)'" }.joined(separator: ", ")
                throw .cannotRemove(key: key, reason: "it is not a key of a schedule file; the keys are \(names)")
            }
            guard !changed.contains(key) else {
                throw .cannotRemove(key: key, reason: "the same edit gives a value for it; give the value or remove the key, not the two")
            }
        }
    }

    /// Gives the time zone of the first value that names one.
    ///
    /// - Parameter values: The `timeZone` values, first choice first.
    /// - Returns: The time zone of the first value that names a known time
    ///   zone, or the current time zone.
    static func timeZone(of values: [String?]) -> TimeZone {
        values.lazy.compactMap { value in ScheduleDefinitionRules.given(value).flatMap(TimeZone.init(identifier:)) }
            .first ?? .current
    }

    /// A text value: a scalar in double quotes.
    ///
    /// - Parameter value: The text.
    /// - Returns: The node.
    static func text(_ value: String) -> Node {
        Node(value, Tag(.str), .doubleQuoted)
    }

    /// A `true` or `false` value.
    ///
    /// - Parameter value: The flag.
    /// - Returns: The node.
    static func flag(_ value: Bool) -> Node {
        Node(value ? "true" : "false", Tag(.bool))
    }

    /// A list of text in the flow style, for example `["a", "b"]`.
    ///
    /// - Parameter values: The texts.
    /// - Returns: The node.
    static func list(_ values: [String]) -> Node {
        .sequence(Node.Sequence(values.map(text), Tag(.seq), .flow))
    }

    /// Gives the text that a new `schedule` value is written as.
    ///
    /// - Parameters:
    ///   - value: The value of the call.
    ///   - timeZone: The time zone of the schedule.
    ///   - now: The current time. A one-time schedule must be later.
    /// - Returns: The normalized form of a direct form. A blank text, and a
    ///   text that is not a direct form, stay as they are: the read of the
    ///   new file gives the finding.
    /// - Throws: `refusedSchedule` for a direct form that a schedule cannot
    ///   take at `now`.
    private static func normalized(
        schedule value: String, in timeZone: TimeZone, at now: Date
    ) throws(ScheduleWriterError) -> String {
        guard let given = ScheduleDefinitionRules.given(value) else {
            return value
        }
        switch AgentScheduleSpec.parse(given, timeZone: timeZone, now: now) {
        case .parsed(let spec):
            return spec.normalized(timeZone: timeZone)
        case .refused(let reason):
            throw .refusedSchedule(value: given, reason: reason)
        case .notDirect:
            return given
        }
    }

    /// Gives the text that a new `until` value is written as.
    ///
    /// - Parameters:
    ///   - value: The value of the call.
    ///   - timeZone: The time zone of the schedule.
    ///   - now: The current time. The `until` time must be later.
    /// - Returns: The ISO 8601 time with the offset of `timeZone`. A blank
    ///   text, and a text that is not a date and time, stay as they are.
    /// - Throws: `untilNotLater` for a time that is not later than `now`.
    private static func normalized(
        until value: String, in timeZone: TimeZone, at now: Date
    ) throws(ScheduleWriterError) -> String {
        guard let given = ScheduleDefinitionRules.given(value),
            let date = AgentScheduleSpec.parseDate(given, timeZone: timeZone)
        else {
            return value
        }
        guard date > now else {
            throw .untilNotLater(given)
        }
        return AgentScheduleSpec.formatted(date, in: timeZone)
    }
}
