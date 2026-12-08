import Foundation
import FoundationModelsExtras

/// The answers of the schedule operations of the `agents` tool.
enum AgentsToolScheduleText {
    /// The count of next firings that a new task shows.
    static let shownFiringCount = 3

    /// Gives the answer of `list schedules` when no task passes the filter.
    ///
    /// - Parameter unknownKeys: The keys of the filter that no task has.
    /// - Returns: The text, and a line with the keys when there are some.
    static func noMatchingSchedules(unknownKeys: [String]) -> String {
        AgentsToolText.naming(unknownKeys, noun: "scheduled agent", after: "No scheduled agent matches this filter.")
    }

    /// The answer of `list schedules` with no task.
    static let noSchedules = "You have no scheduled agents."

    /// The answer of `list schedules` with a `sessionId` whose session has no
    /// task.
    ///
    /// - Parameter session: The id that the model gave.
    /// - Returns: The text.
    static func noSchedules(ofSession session: String) -> String {
        "The session \(session) has no scheduled agents."
    }

    /// The corrective for a `count` below one.
    static let countBelowOne = "The count must be 1 or more. Leave it out for no count."

    /// The corrective for an id that names no task of the session.
    ///
    /// - Parameter id: The id that the model gave.
    /// - Returns: The text.
    static func unknownSchedule(_ id: String) -> String {
        "No scheduled agent of yours has the id \(id). Use {\"op\": \"list schedules\"} to see your scheduled agents."
    }

    /// The corrective of `schedule agent` for a `sessionId` that is not the
    /// calling session.
    ///
    /// - Parameter session: The id that the model gave.
    /// - Returns: The text.
    static func otherSession(_ session: String) -> String {
        "The session \(session) is not your session. You can schedule an agent only for your session, because each "
            + "result goes to the session that owns the schedule. Leave out sessionId. No schedule was made."
    }

    /// The text for a change of a task that ended.
    ///
    /// - Parameter task: The task.
    /// - Returns: The text.
    static func endedSchedule(_ task: AgentScheduledTask) -> String {
        "The scheduled agent \(task.id) has ended and cannot change. Make a new one."
    }

    /// The corrective for a time zone that is not known.
    ///
    /// - Parameter identifier: The identifier that the model gave.
    /// - Returns: The text.
    static func unknownTimeZone(_ identifier: String) -> String {
        "The time zone \(identifier) is not known. Give an IANA name, for example America/New_York or UTC."
    }

    /// The corrective for an `until` that is not a date and time.
    ///
    /// - Parameter text: The text that the model gave.
    /// - Returns: The text.
    static func badUntil(_ text: String) -> String {
        "The until value '\(text)' is not a date and time. Give an ISO time, for example 2026-11-20T18:00."
    }

    /// The corrective for an `until` in the past.
    ///
    /// - Parameter text: The text that the model gave.
    /// - Returns: The text.
    static func pastUntil(_ text: String) -> String {
        "The until time \(text) is in the past."
    }

    /// The answer of `schedule agent`: the task, the normalized schedule, the
    /// time zone, the next firings and the end.
    ///
    /// - Parameters:
    ///   - task: The new task.
    ///   - now: The current time.
    /// - Returns: The text.
    static func created(_ task: AgentScheduledTask, now: Date) -> String {
        let read = task.english.map { ", read from \"\($0)\"" } ?? ""
        let firings = task.upcoming(after: now, count: shownFiringCount)
            .map { "- \(AgentScheduleSpec.formatted($0, in: task.timeZone))" }
        return ([
            "Scheduled task \"\(task.name)\" (\(task.id)): agent \(task.agent).",
            "Schedule: \(task.schedule) (\(task.timeZoneIdentifier))\(read).",
            "Next firings:"
        ] + firings + [
            "Ends: \(end(of: task)).",
            "Each firing runs the agent in a new run. Its result comes to you as mail after each firing."
        ]).joined(separator: "\n")
    }

    /// One line of `list schedules`.
    ///
    /// - Parameter task: The task.
    /// - Returns: The line.
    static func line(of task: AgentScheduledTask) -> String {
        let next = task.nextFiring.map { AgentScheduleSpec.formatted($0, in: task.timeZone) } ?? "none"
        return "- \(task.id) \"\(task.name)\": agent \(task.agent), \(task.schedule) (\(task.timeZoneIdentifier)), "
            + "\(state(of: task)), next \(next), runs \(task.runCount), skipped \(task.skippedCount), "
            + "missed \(task.missedCount), ends \(end(of: task))"
    }

    /// The sentence for a task whose line alone does not fit the room of one
    /// result: the text of the line is cut.
    static let readingCutTask =
        "The line of this scheduled agent is cut. Call show schedule with its id to read it in full."

    /// The answer of `list schedules` for one page: the line of each task,
    /// the last results, then the cursor of the next page while more tasks
    /// follow.
    ///
    /// A page whose lines do not fit the room of one result gives fewer
    /// lines, and its cursor names the last line that stays
    /// (`Page.fitted(in:render:readingItem:)` of Extras). The last results
    /// of the lines that stay get the room that is left, and a cut has a mark
    /// that names `show schedule`.
    ///
    /// - Parameters:
    ///   - page: The page of the tasks.
    ///   - emptyText: The text for an empty page.
    ///   - pages: The end of each page of the list.
    ///   - budget: The room for the result of the call, or `nil` for no limit.
    /// - Returns: The text.
    /// - Throws: The error of the token counter of the host.
    static func listing(
        _ page: Page<AgentScheduleSearchEntry>, whenEmpty emptyText: String, pages: AgentsToolPage,
        in budget: ModelTextBudget?
    ) async throws -> String {
        guard !page.items.isEmpty else { return emptyText }
        let fitted = try await page.fitted(in: budget, render: { entries in lines(of: entries.map(\.task)) }) { _ in
            readingCutTask
        }
        let end = fitted.nextCursor.map { cursor in "\n\n" + pages.nextPage(after: cursor) } ?? ""
        let results = page.items.prefix(fitted.itemCount).map(\.task).compactMap { task in
            task.lastResult.map { "- \(task.id): \($0)" }
        }
        guard !results.isEmpty else { return fitted.text + end }
        let head = fitted.text + "\n\nLast results:\n"
        let fittedResults = try await ModelText.fitted(
            results.joined(separator: "\n"), beside: head + end, in: budget
        ) { _ in
            #"To read one last result, call the tool "agents" with {"op": "show schedule", "id": "<id>"}."#
        }
        return head + fittedResults.text + end
    }

    /// The lines of some tasks of `list schedules`.
    ///
    /// - Parameter tasks: The tasks.
    /// - Returns: One line for each task.
    private static func lines(of tasks: [AgentScheduledTask]) -> String {
        tasks.map(line(of:)).joined(separator: "\n")
    }

    /// The answer of `show schedule`, `edit schedule`, `pause schedule`,
    /// `resume schedule` and `cancel schedule`: the line of the task, its
    /// prompt and its full last result.
    ///
    /// - Parameter task: The task.
    /// - Returns: The text.
    static func detail(of task: AgentScheduledTask) -> String {
        [line(of: task), "Prompt: \(task.prompt)", "Last result: \(task.lastResult ?? "none")"]
            .joined(separator: "\n")
    }

    /// The answer of `run schedule`.
    ///
    /// - Parameters:
    ///   - firing: What the firing did.
    ///   - task: The task.
    /// - Returns: The text.
    static func ran(_ firing: AgentScheduleFiring, of task: AgentScheduledTask) -> String {
        switch firing {
        case .started(let runID):
            "The scheduled agent \"\(task.name)\" started the run \(runID). Its result comes to you as mail."
        case .skipped:
            "The scheduled agent \"\(task.name)\" did not start: the run of its last firing still works."
        case .failed(let reason):
            "The scheduled agent \"\(task.name)\" did not start: \(reason)"
        case .notFound:
            "The scheduled agent \"\(task.name)\" has ended and does not run."
        }
    }

    /// The state of a task, with the reason of its end.
    ///
    /// - Parameter task: The task.
    /// - Returns: The text.
    private static func state(of task: AgentScheduledTask) -> String {
        guard task.state == .ended, let reason = task.endReason else { return task.state.rawValue }
        return "ended (\(reason))"
    }

    /// The end of a task.
    ///
    /// - Parameter task: The task.
    /// - Returns: The time of the end, the count of firings, or the one firing.
    private static func end(of task: AgentScheduledTask) -> String {
        if let end = task.end {
            return AgentScheduleSpec.formatted(end, in: task.timeZone)
        }
        if let maxRuns = task.maxRuns {
            return "after \(maxRuns) firing\(maxRuns == 1 ? "" : "s")"
        }
        return task.spec.isRecurring ? "never" : "after its one firing"
    }
}
