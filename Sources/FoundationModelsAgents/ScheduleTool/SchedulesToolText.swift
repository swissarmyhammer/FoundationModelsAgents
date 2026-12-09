import Foundation
import FoundationModelsExtras
import FoundationModelsSkills

/// The plain-text answers of the `schedules` tool.
///
/// Each answer is text for the model. A corrective text tells the model what
/// was wrong and what it can do now, in the same turn. No answer shows the id
/// of a Mac: this Mac has its display name, and each other Mac is "another
/// Mac".
enum SchedulesToolText {
    /// The noun of the tool, for the shared texts.
    static let noun = SchedulesAliases.schedule.singular

    /// The answer of `list schedules` when the catalog has no schedule.
    static let noSchedules = "No schedules are in the catalog. Use add schedule to make one."

    /// The answer of a list or a search with no match.
    static let noMatchingSchedules = "No schedule matches."

    /// The sentence after the cursor of a page of `list schedules`.
    static let moreSchedules = "More schedules follow."

    /// The sentence for a schedule whose line alone does not fit the room of
    /// one result.
    static let readingCut = "The line of this schedule is cut. Call show schedule with its id to read it in full."

    /// The sentence after the lines of a page with a copy in the Trash.
    static let restoreSentence =
        "To put a schedule back, use 'restore schedule' with its id, and with its trash id when the Trash has more "
        + "than one copy of it. 'empty trash' deletes a schedule in the Trash for good."

    /// The answer part of a trash that tells how to restore the schedule.
    static let trashNext = "Use 'restore schedule' to put it back. Only 'empty trash' deletes it for good."

    /// The text of a value that is not there.
    private static let none = "none"

    /// The text between two parts of a line.
    private static let partSeparator = "; "

    /// The refusal of a search with a query that holds no text, with the code
    /// `INVALID_QUERY` of a search.
    static let blankQuery = AgentsToolRefusal(
        code: SearchQueryError.code,
        texts: TwoPartText(
            message: "There’s nothing to look for.",
            correction: "The query is blank. Put the words of the schedule that you look for in the query."))

    /// The end of a page of `list schedules`.
    ///
    /// - Parameter hasFilter: Whether the call has a filter.
    /// - Returns: The end.
    private static func listPages(hasFilter: Bool) -> AgentsToolPage {
        AgentsToolPage(
            op: SchedulesList.opString, moreSentence: moreSchedules, sameParameters: hasFilter ? ["filter"] : [])
    }

    /// The end of a page of `search schedules`.
    private static let searchPages = AgentsToolPage(
        op: SchedulesSearch.opString, moreSentence: "More schedules match.", sameParameters: ["query"])

    /// Gives the answer of `list schedules` for one page: one line for each
    /// entry, the restore sentence when the page has a copy in the Trash, and
    /// the cursor of the next page while more entries follow. A page that
    /// does not fit the room of one result gives fewer lines, and its cursor
    /// names the last line that stays (`Page.fitted(in:render:readingItem:)`).
    ///
    /// - Parameters:
    ///   - page: The page.
    ///   - hasFilter: Whether the call has a filter.
    /// - Returns: The text, or ``AgentsToolPage/noMoreItems`` for an empty
    ///   page.
    /// - Throws: The error of the token counter of the host.
    static func page(_ page: Page<ScheduleListEntry>, hasFilter: Bool) async throws -> String {
        guard !page.items.isEmpty else {
            return AgentsToolPage.noMoreItems
        }
        let fitted = try await page.fitted(
            in: ToolContext.current?.modelTextBudget, render: { $0.map(\.line).joined(separator: "\n") }
        ) { _ in readingCut }
        let restore = page.items.contains { $0.trashed != nil } ? [restoreSentence] : []
        let next = fitted.nextCursor.map { listPages(hasFilter: hasFilter).nextPage(after: $0) }
        return AgentsToolWriteText.joined([fitted.text] + restore + [next].compactMap(\.self))
    }

    /// Gives the answer of `search schedules` for one page. Lines that do not
    /// fit the budget have a cut with a mark; the cursor is always complete.
    ///
    /// - Parameters:
    ///   - entries: The schedules of the page, best first. It is not empty.
    ///   - next: The cursor of the next page, or `nil` on the last page.
    /// - Returns: The text.
    /// - Throws: The error of the token counter of the host.
    static func searchPage(_ entries: [ScheduleListEntry], next: SearchCursor?) async throws -> String {
        let end = next.map { "\n\n" + searchPages.nextPage(after: "\($0)") } ?? ""
        let fitted = try await ModelText.fitted(
            entries.map(\.line).joined(separator: "\n"), beside: end, in: ToolContext.current?.modelTextBudget
        ) { _ in "Call search schedules with a smaller limit to read the rest in pages." }
        return fitted.text + end
    }

    /// Gives the text of this Mac.
    ///
    /// - Parameter name: The display name of this Mac.
    /// - Returns: `on <name> (this Mac)`.
    static func onThisMac(named name: String) -> String {
        "on \(name) (this Mac)"
    }

    /// Gives the Mac of a schedule as the model reads it: the Mac of the
    /// view, and for a schedule that this Mac does not fire, the one call
    /// that moves it to this Mac (``ScheduleState/moveToThisMac(id:)``). The
    /// call is for the model only, thus the `machine` field of the endpoint
    /// does not hold it.
    ///
    /// - Parameter view: The schedule and its state on this Mac.
    /// - Returns: The text.
    static func machine(of view: ScheduleItemView) -> String {
        let move = ScheduleState.moveToThisMac(id: view.definition.id)
        if view.isOnAnotherMac {
            return "\(view.machine). \(move)"
        }
        return view.definition.machine == nil ? "\(view.machine) \(move)" : view.machine
    }

    /// Gives the corrective of a `machine` value that is not the word of the
    /// tool or the id of a Mac of the query `machines`.
    ///
    /// - Parameter value: The value of the call.
    /// - Returns: The text.
    static func unknownMachine(_ value: String) -> String {
        "The machine '\(value)' is not known. Give \"\(ScheduleDefinitionRules.thisMachineWord)\" for this Mac, or "
            + "the id of a Mac that the query `\(SchedulesGraph.machinesField)` gives; to read the ids, "
            + GroupCorrection.use("`\(SchedulesGraph.machinesField) { id name }`", in: GroupCorrection.schedules)
            + " Do not give the name of a Mac. Leave machine out to keep the Mac of the schedule."
    }

    /// Gives the line of a schedule that loaded.
    ///
    /// - Parameter view: The schedule and its state on this Mac.
    /// - Returns: `- <id>: <title> (state: <STATE>; <machine>; next firing <time>)`.
    static func line(of view: ScheduleItemView) -> String {
        let definition = view.definition
        let state = view.state
        let stateText = "state: \(view.stateName)" + (state?.endReason.map { ", because \($0)" } ?? "")
        let next = state?.nextFiring.map { "next firing \(time($0, of: definition))" }
        let parts = [stateText, machine(of: view), next].compactMap(\.self).joined(separator: partSeparator)
        return "- \(definition.id): \(summary(of: definition)) (\(parts))"
    }

    /// Gives the line of a schedule file that did not load.
    ///
    /// - Parameter failure: The file and its first skip.
    /// - Returns: `- <id>: this file did not load, because <reason>. …`.
    static func line(of failure: ScheduleLoadFailure) -> String {
        "- \(failure.id): \(didNotLoad(failure))"
    }

    /// Gives the sentence of a schedule file that did not load.
    ///
    /// - Parameter failure: The file and its first skip.
    /// - Returns: The sentence, with the file and how to correct it.
    static func didNotLoad(_ failure: ScheduleLoadFailure) -> String {
        didNotLoad(reason: failure.skip.message, file: failure.skip.provenance.url.path)
    }

    /// Gives the sentence of a schedule file that did not load, from its
    /// parts.
    ///
    /// - Parameters:
    ///   - reason: The text of the first skip of the file.
    ///   - file: The path of the file.
    /// - Returns: The sentence, with the file and how to correct it.
    static func didNotLoad(reason: String, file: String) -> String {
        "this file did not load, because \(reason). File `\(file)`. "
            + "Correct it with edit schedule; list diagnostics gives each finding."
    }

    /// Gives the line of a schedule copy in the Trash.
    ///
    /// - Parameters:
    ///   - copy: The copy.
    ///   - title: The title of its file, or `nil`.
    /// - Returns: `- <id> (in the Trash of the <layer> layer, trash id `<id>`): <title>`.
    static func line(of copy: TrashedCopy, title: String?) -> String {
        "- \(copy.id) (in the Trash of the \(copy.layer.rawValue) layer, trash id `\(copy.trashID)`): "
            + (title ?? copy.id)
    }

    /// Gives the name of a schedule in a line: its title, or the first line
    /// of its prompt.
    ///
    /// - Parameter definition: The schedule.
    /// - Returns: The text.
    private static func summary(of definition: ScheduleDefinition) -> String {
        definition.title
            ?? definition.prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? definition.id
    }

    /// Gives a time in the time zone of a schedule.
    ///
    /// - Parameters:
    ///   - date: The time.
    ///   - definition: The schedule.
    /// - Returns: The ISO 8601 text with the offset of the time zone.
    private static func time(_ date: Date, of definition: ScheduleDefinition) -> String {
        AgentScheduleSpec.formatted(date, in: definition.timeZone)
    }

    /// Gives the answer of `show schedule`: one `field: value` line for each
    /// field, the state on this Mac, the diagnostics, and the prompt last.
    ///
    /// - Parameters:
    ///   - view: The schedule and its state on this Mac.
    ///   - catalog: The catalog, for the tags and the diagnostics.
    /// - Returns: The lines.
    static func details(of view: ScheduleItemView, in catalog: ScheduleCatalog) -> String {
        let definition = view.definition
        let timed = { (date: Date?) in date.map { time($0, of: definition) } ?? none }
        let tags = catalog.tags(of: definition.id)
        let diagnostics = catalog.diagnostics.filter { $0.schedule == definition.id }.map(CatalogDiagnostic.init(_:))
            .map(AgentsToolWriteText.line(of:))
        let header = [
            "id: \(definition.id)", "title: \(definition.title ?? none)", "state: \(view.stateName)",
            "machine: \(machine(of: view))"
        ]
        let stateLines = view.state.map { state in
            [state.endReason.map { "endReason: \($0)" }].compactMap(\.self) + [
                "nextFiring: \(timed(state.nextFiring))", "lastFiring: \(timed(state.lastFiring))",
                "lastResult: \(state.lastResult ?? none)", "runCount: \(state.runCount)",
                "skippedCount: \(state.skippedCount)", "missedCount: \(state.missedCount)"
            ]
        } ?? []
        let fileLines = [
            "schedule: \(definition.schedule.normalized(timeZone: definition.timeZone))",
            "scheduleText: \(definition.scheduleText ?? none)", "timeZone: \(definition.timeZone.identifier)",
            "agent: \(definition.agent)", "until: \(timed(definition.until))",
            "count: \(definition.count.map(String.init) ?? none)", "enabled: \(definition.isEnabled)",
            "tags: \(tags.isEmpty ? none : tags.joined(separator: ", "))",
            "folder: \(definition.folder?.path ?? none)", "notify: \(definition.notify?.description ?? none)",
            "layer: \(definition.layer.rawValue)", "file: \(definition.url.path)",
            "diagnostics:" + (diagnostics.isEmpty ? " \(none)" : "\n" + diagnostics.joined(separator: "\n")),
            "prompt:\n\(definition.prompt)"
        ]
        return (header + stateLines + fileLines).joined(separator: "\n")
    }

    /// Gives the answer of a write, with the line of the schedule after the
    /// write.
    ///
    /// - Parameters:
    ///   - sentence: The first sentence of the write.
    ///   - id: The id of the schedule.
    ///   - layer: The layer of the write.
    ///   - changed: Each file or folder that the write changed.
    ///   - line: The line of the schedule after the write, or `nil`.
    /// - Returns: The text.
    static func written(
        _ sentence: AgentsToolWriteText.Sentence, id: String, layer: AgentWriteLayer, changed: [URL], line: String?
    ) -> String {
        AgentsToolWriteText.joined(
            [sentence.text(id: id, layer: layer, changed: changed, noun: noun)] + [line].compactMap(\.self))
    }

    /// Gives the answer of a write that changed no file.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - state: What the schedule already is, for example `on`.
    /// - Returns: The text.
    static func unchanged(_ id: String, already state: String) -> String {
        "The schedule `\(id)` \(state). No file changed."
    }

    /// Gives the answer of `start schedule`.
    ///
    /// - Parameters:
    ///   - start: What the start did.
    ///   - view: The schedule and its state on this Mac.
    /// - Returns: The answer, or the `toolAnswer` of the refusal of a
    ///   schedule that cannot start.
    static func started(_ start: ScheduleStartNow, of view: ScheduleItemView) -> AgentsToolAnswer {
        switch startResult(start, of: view) {
        case .success(let text): .success(text)
        case .failure(let refusal): .corrective(refusal.toolAnswer)
        }
    }

    /// Gives the result of a start: the text of a start that started a
    /// firing, or the refusal of a start that started no run. The tool and
    /// the endpoint read it.
    ///
    /// - Parameters:
    ///   - start: What the start did.
    ///   - view: The schedule and its state on this Mac.
    /// - Returns: The text, or the refusal.
    static func startResult(
        _ start: ScheduleStartNow, of view: ScheduleItemView
    ) -> Result<String, ScheduleStartRefusal> {
        let id = view.definition.id
        switch start {
        case .started(let runID, let firing):
            return .success(
                "Started firing \(firing) of the schedule `\(id)` now: the run `\(runID)`. The schedule does not "
                    + "move. When the run ends, show schedule gives its result as lastResult.")
        case .failed(let firing, let reason):
            return .success("Firing \(firing) of the schedule `\(id)` could not start a run: \(reason)")
        case .running(let runID):
            return .failure(.running(id: id, runID: "\(runID)"))
        case .ended(let end):
            return .failure(.ended(id: id, reason: end.reason(in: view.definition.timeZone)))
        case .notOnThisMachine:
            guard view.isOnAnotherMac || view.definition.machine == nil else {
                return .failure(.notRead(id: id))
            }
            let place = view.isOnAnotherMac ? "It is \(machine(of: view))" : machine(of: view)
            return .failure(.notHere(id: id, place: place))
        }
    }
}
