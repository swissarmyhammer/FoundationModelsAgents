import Foundation
import FoundationModelsExtras

/// The reason why `ScheduleWriter` refused or could not do a write.
///
/// Each case is one two-part error (Extras `docs/SHARED-SURFACES.md`, "The
/// two-part error"): a ``code``, a ``message`` for a person and a
/// ``correction`` for a model. The `schedules` tool answers its
/// `toolAnswer`, and the `schedules` endpoint gives the same value as a
/// GraphQL error.
enum ScheduleWriterError: CoordinatedWriteError, CodedError, Equatable {
    /// The id is not a valid schedule id: the id rule of an agent folder name
    /// (`AgentDefinitionRules.isValidID`).
    case invalidID(String)

    /// The schedule exists in the target layer, thus an add cannot write it.
    case alreadyExists(id: String, layer: AgentWriteLayer)

    /// The schedule does not exist in the target layer. `layer` is `nil`
    /// when the call names no layer. `existsIn` holds each write layer that
    /// holds the schedule, lowest precedence first.
    case notFound(id: String, layer: AgentWriteLayer?, existsIn: [AgentWriteLayer])

    /// The stack has no local layer of this write layer.
    case layerUnavailable(AgentWriteLayer)

    /// The schedule document is a placeholder of a sync engine, thus its
    /// text cannot be read yet.
    case notLocal(String)

    /// The line edit of the frontmatter of the `SCHEDULE.md` refused the
    /// change (`FrontmatterLineEdit`), thus no key changes. `reason` tells
    /// what a person must correct in the file (`FrontmatterEditRefusal`).
    case uneditableFrontmatter(id: String, reason: String)

    /// The write gives the `SCHEDULE.md` new findings of the schedule rules.
    /// `findings` holds the text of each one.
    case invalidFile(id: String, findings: [String])

    /// The `schedule` value is a direct form that a schedule cannot take at
    /// the current time, for example a one-time schedule in the past.
    case refusedSchedule(value: String, reason: String)

    /// The `until` value is not later than the current time, thus the
    /// schedule would end at once.
    case untilNotLater(String)

    /// The schedule has ended, thus it cannot be turned on. `timeZone` is
    /// the time zone of the schedule, for the time in the message.
    case ended(id: String, end: ScheduleEnd, timeZone: TimeZone)

    /// An edit names a key to remove that it cannot remove. `reason` tells
    /// why.
    case cannotRemove(key: String, reason: String)

    /// The tag change is refused by `CatalogTags.edit(add:remove:)`: an
    /// empty tag, or a tag in both lists. Its code is `INVALID_TAGS`.
    case invalidTags(TagEditError)

    /// The shared write of Extras (`CatalogTags.write`) could not write the
    /// `SCHEDULE.md` or the facts file. The value is its message
    /// (`TagWriteError`). Its code is `FILE_FAILED`.
    case fileFailed(String)

    /// No schedule copy in the Trash has these ids or trash ids.
    case notInTrash(ids: [String])

    /// A live schedule with the id is in the layer that a restore writes to,
    /// thus the restore changed nothing.
    case restoreBlocked(id: String, layer: AgentWriteLayer)

    /// An `empty trash` gave an empty list of ids.
    case noTrashIDs

    /// The file coordinator could not coordinate the access. The value is the
    /// description of its error.
    case coordinationFailed(String)

    /// The file system refused the write or the delete. The value is the
    /// description of its error.
    case writeFailed(String)


    /// The sentence of ``ended(id:end:timeZone:)`` that tells that the
    /// writer reads the file alone, and that `ScheduleRunner` decides the
    /// end from its record. Thus the correction and the state of the
    /// scheduler do not disagree in front of a person.
    static let fileView = "The scheduler of each Mac decides the end from its own record of the schedule."

    /// The sentence of ``ended(id:end:timeZone:)`` that tells how a schedule
    /// becomes active again.
    static let reactivation = "An edit of 'until', 'count' or 'schedule' makes an ended schedule active again."

    /// The group of the fields that a correction names.
    private static let group = GroupCorrection.schedules

    /// The text between two items of a list.
    private static let listSeparator = ", "

    /// The code of the error, the same code that the `schedules` endpoint
    /// gives: `SCHEDULE_EXISTS`, `NOT_FOUND`, `INTERNAL` for a failed file
    /// access, the shared codes of the tags design (`CatalogTags.Code`), and
    /// `INVALID_SCHEDULE` for each other error.
    var code: String {
        switch self {
        case .alreadyExists, .restoreBlocked:
            SchedulesAliases.schedule.errorCodes.exists
        case .notFound, .notInTrash:
            ToolkitCode.notFound
        case .coordinationFailed, .writeFailed:
            ToolkitCode.internalFailure
        case .uneditableFrontmatter:
            CatalogTags.Code.uneditableFile
        case .invalidTags:
            CatalogTags.Code.invalidTags
        case .fileFailed:
            CatalogTags.Code.fileFailed
        case .invalidID, .layerUnavailable, .notLocal, .invalidFile, .refusedSchedule, .untilNotLater, .ended,
            .cannotRemove, .noTrashIDs:
            SchedulesAliases.schedule.errorCodes.invalid
        }
    }

    /// The text for a person, in Apple's style: what is wrong. It names no
    /// operation, tool, field or argument.
    var message: String {
        texts.message
    }

    /// The text for a model: what is wrong, and what to do next. It names
    /// the field of the group `schedules`.
    var correction: String? {
        texts.correction
    }

    /// The two texts of the error. Each case has an arm of its own, thus a
    /// new case does not compile until it has its texts.
    private var texts: TwoPartText {
        switch self {
        case .invalidID(let id): Self.invalidIDTexts(id)
        case .alreadyExists(let id, let layer): Self.alreadyExistsTexts(id: id, layer: layer)
        case .notFound(let id, let layer, let existsIn): Self.notFoundTexts(id: id, layer: layer, existsIn: existsIn)
        case .layerUnavailable(let layer): AgentWriterError.layerUnavailableTexts(layer)
        case .notLocal(let id): Self.notLocalTexts(id)
        case .uneditableFrontmatter(let id, let reason): Self.uneditableFrontmatterTexts(id: id, reason: reason)
        case .invalidFile(let id, let findings): Self.invalidFileTexts(id: id, findings: findings)
        case .refusedSchedule(let value, let reason): Self.refusedScheduleTexts(value: value, reason: reason)
        case .untilNotLater(let value): Self.untilNotLaterTexts(value)
        case .ended(let id, let end, let timeZone): Self.endedTexts(id: id, end: end, timeZone: timeZone)
        case .cannotRemove(let key, let reason): Self.cannotRemoveTexts(key: key, reason: reason)
        case .invalidTags(let error):
            TwoPartText(message: AgentWriterError.tagMessage(of: error), correction: error.message)
        case .fileFailed(let reason): AgentWriterError.fileFailedTexts(reason: reason)
        case .notInTrash(let ids): Self.notInTrashTexts(ids: ids)
        case .restoreBlocked(let id, let layer): Self.restoreBlockedTexts(id: id, layer: layer)
        case .noTrashIDs: Self.noTrashIDsTexts
        case .coordinationFailed(let reason): AgentWriterError.coordinationTexts(reason: reason)
        case .writeFailed(let reason): AgentWriterError.writeTexts(reason: reason)
        }
    }

    // MARK: - The texts of an id, and of a schedule that is, or is not, in a layer

    /// Gives the texts of ``invalidID(_:)``.
    ///
    /// - Parameter id: The id that is not valid.
    /// - Returns: The texts.
    private static func invalidIDTexts(_ id: String) -> TwoPartText {
        TwoPartText(
            message: "“\(id)” can’t be used as the ID of a schedule.",
            correction: "The id '\(id)' is not valid. A schedule id has 1 to \(AgentDefinition.idCharacterLimit) "
                + "characters of a-z, 0-9 and '-'. It does not start or end with '-', and it does not contain "
                + "'--'. Use a different id.")
    }

    /// Gives the texts of ``alreadyExists(id:layer:)``.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer.
    /// - Returns: The texts.
    private static func alreadyExistsTexts(id: String, layer: AgentWriteLayer) -> TwoPartText {
        TwoPartText(
            message: "The schedule “\(id)” already exists in the \(layer.rawValue) layer.",
            correction: "The schedule '\(id)' exists in the '\(layer.rawValue)' layer. To change it, "
                + GroupCorrection.use("update(input: {id: \(GroupCorrection.quoted(id))})", in: group))
    }

    /// Gives the texts of ``notFound(id:layer:existsIn:)``.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` when the call names none.
    ///   - existsIn: Each write layer that holds the schedule.
    /// - Returns: The texts.
    private static func notFoundTexts(id: String, layer: AgentWriteLayer?, existsIn: [AgentWriteLayer]) -> TwoPartText {
        TwoPartText(
            message: layer.map { "The schedule “\(id)” isn’t in the \($0.rawValue) layer." }
                ?? "The schedule “\(id)” doesn’t exist.",
            correction: notFoundCorrection(id: id, layer: layer, existsIn: existsIn))
    }

    /// Gives the texts of ``notLocal(_:)``: a schedule file that a sync
    /// engine did not download.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The texts.
    private static func notLocalTexts(_ id: String) -> TwoPartText {
        TwoPartText(
            message: "The file of “\(id)” isn’t downloaded yet. Try again when it’s on this Mac.",
            correction: "The file of the schedule '\(id)' is not local yet: the sync engine has not downloaded it. "
                + "Try again when the file is local.")
    }

    // MARK: - The texts of a value or a file that the write cannot take

    /// Gives the texts of ``uneditableFrontmatter(id:reason:)``.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - reason: Why the line edit refused the change.
    /// - Returns: The texts.
    private static func uneditableFrontmatterTexts(id: String, reason: String) -> TwoPartText {
        TwoPartText(
            message: "The settings at the top of the file of “\(id)” can’t be changed, so nothing changed.",
            correction: "The frontmatter of the SCHEDULE.md of '\(id)' cannot change line by line, thus no file "
                + "changed: \(reason) Correct the file, then try again.")
    }

    /// Gives the texts of ``invalidFile(id:findings:)``.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - findings: The text of each finding.
    /// - Returns: The texts.
    private static func invalidFileTexts(id: String, findings: [String]) -> TwoPartText {
        TwoPartText(
            message: "The schedule “\(id)” isn’t valid: \(findings.joined(separator: "; ")).",
            correction: "The schedule '\(id)' is not valid: \(findings.joined(separator: "; ")). No file "
                + "changed. Correct the values that the findings name, then send the call again.")
    }

    /// Gives the texts of ``refusedSchedule(value:reason:)``.
    ///
    /// - Parameters:
    ///   - value: The `schedule` value.
    ///   - reason: Why the schedule cannot take it.
    /// - Returns: The texts.
    private static func refusedScheduleTexts(value: String, reason: String) -> TwoPartText {
        TwoPartText(
            message: "“\(value)” can’t be used as the time of a schedule. \(reason)",
            correction: "The 'schedule' value '\(value)' is refused: \(reason) Give a different 'schedule'.")
    }

    /// Gives the texts of ``untilNotLater(_:)``.
    ///
    /// - Parameter value: The `until` value.
    /// - Returns: The texts.
    private static func untilNotLaterTexts(_ value: String) -> TwoPartText {
        TwoPartText(
            message: "The end time \(value) has already passed, so the schedule would end right away.",
            correction: "The 'until' value '\(value)' is not later than now, thus the schedule would end at "
                + "once. Give a later time, or remove 'until'.")
    }

    /// Gives the texts of ``ended(id:end:timeZone:)``.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - end: The end.
    ///   - timeZone: The time zone of the schedule, for the time in the text.
    /// - Returns: The texts.
    private static func endedTexts(id: String, end: ScheduleEnd, timeZone: TimeZone) -> TwoPartText {
        TwoPartText(
            message: "The schedule “\(id)” has ended, so it can’t be turned on.",
            correction: endedCorrection(id: id, end: end, timeZone: timeZone))
    }

    /// Gives the texts of ``cannotRemove(key:reason:)``: a key that an edit
    /// cannot remove.
    ///
    /// - Parameters:
    ///   - key: The key.
    ///   - reason: Why the edit cannot remove it.
    /// - Returns: The texts.
    private static func cannotRemoveTexts(key: String, reason: String) -> TwoPartText {
        TwoPartText(
            message: "“\(key)” can’t be removed: \(reason).",
            correction: "The key '\(key)' cannot be removed: \(reason). Leave it out of the keys to remove.")
    }

    // MARK: - The texts of the Trash

    /// Gives the texts of ``notInTrash(ids:)``.
    ///
    /// - Parameter ids: The ids that select no copy in the Trash.
    /// - Returns: The texts.
    private static func notInTrashTexts(ids: [String]) -> TwoPartText {
        TwoPartText(
            message: AgentWriterError.notInTrashMessage(ids: ids, noun: SchedulesAliases.schedule),
            correction: "No schedule with the id or the trash id "
                + ids.map { "'\($0)'" }.joined(separator: listSeparator) + " is in the Trash. "
                + Trash.searchCorrective(group: group))
    }

    /// Gives the texts of ``restoreBlocked(id:layer:)``.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The layer that the restore writes to.
    /// - Returns: The texts.
    private static func restoreBlockedTexts(id: String, layer: AgentWriteLayer) -> TwoPartText {
        TwoPartText(
            message: "The schedule “\(id)” is already in the \(layer.rawValue) layer, so nothing was restored.",
            correction: "The schedule '\(id)' is already in the '\(layer.rawValue)' layer, thus the restore "
                + "changed nothing. Move that schedule to the Trash first, and then restore again. To move it, "
                + GroupCorrection.use("trash(input: {id: \(GroupCorrection.quoted(id))})", in: group))
    }

    /// The texts of ``noTrashIDs``.
    private static let noTrashIDsTexts = TwoPartText(
        message: "No schedules were chosen, so nothing was deleted.",
        correction: "The list of ids is empty, thus nothing was deleted. Give one id or more, or leave the ids "
            + "out to delete each schedule in the Trash.")

    /// Gives the correction of ``ended(id:end:timeZone:)``: why the schedule
    /// ended, and the change that makes it active again.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - end: The end.
    ///   - timeZone: The time zone of the schedule, for the time in the text.
    /// - Returns: The text.
    private static func endedCorrection(id: String, end: ScheduleEnd, timeZone: TimeZone) -> String {
        "The schedule '\(id)' cannot be turned on: its file shows that it has ended, because "
            + "\(end.reason(in: timeZone)). \(fileView) \(reactivation) \(correction(of: end)) To make the edit, "
            + GroupCorrection.use("update(input: {id: \(GroupCorrection.quoted(id)), ...})", in: group)
            + " Give enabled: true too when the schedule is off."
    }

    /// Gives the edit that makes a schedule with this end active again.
    ///
    /// - Parameter end: The end.
    /// - Returns: The text, for the correction of ``ended(id:end:timeZone:)``.
    private static func correction(of end: ScheduleEnd) -> String {
        switch end {
        case .oneTimePassed:
            "Here, give a new 'schedule': a later time, or a schedule that fires more than one time."
        case .untilPassed, .untilReached:
            "Here, give a later 'until', or remove 'until'."
        case .countReached:
            "Here, give a larger 'count', or remove 'count'."
        case .noNextFiring:
            "Here, give a new 'schedule' that has a next firing."
        }
    }

    /// Gives the correction of `notFound`.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` when the call names none.
    ///   - existsIn: Each write layer that holds the schedule.
    /// - Returns: The text. It names each layer that holds the schedule, thus
    ///   the caller can select the correct layer.
    private static func notFoundCorrection(id: String, layer: AgentWriteLayer?, existsIn: [AgentWriteLayer]) -> String {
        let toList = " To see the schedules, or to make it, "
            + GroupCorrection.use("list, or add(input: {id: \(GroupCorrection.quoted(id)), ...})", in: group)
        guard let layer else {
            return "The schedule '\(id)' does not exist in the \(AgentWriteLayer.names(quotedWith: "'")) layer."
                + toList
        }
        let missing = "The schedule '\(id)' does not exist in the '\(layer.rawValue)' layer."
        guard !existsIn.isEmpty else {
            return missing + toList
        }
        let layers = existsIn.map { "'\($0.rawValue)'" }.joined(separator: listSeparator)
        return missing + " It exists in these layers: \(layers). Use one of them, or leave out the layer."
    }
}
