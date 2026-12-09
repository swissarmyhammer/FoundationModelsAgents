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

    /// The two texts of the error.
    private var texts: TwoPartText {
        switch self {
        case .invalidID, .alreadyExists, .notFound, .layerUnavailable, .notLocal:
            placeTexts
        case .uneditableFrontmatter, .invalidFile, .refusedSchedule, .untilNotLater, .ended, .cannotRemove:
            valueTexts
        case .invalidTags, .fileFailed, .notInTrash, .restoreBlocked, .noTrashIDs, .coordinationFailed, .writeFailed:
            trashAndAccessTexts
        }
    }

    /// The texts of an id, and of a schedule that is, or is not, in a layer.
    private var placeTexts: TwoPartText {
        switch self {
        case .invalidID(let id):
            TwoPartText(
                message: "“\(id)” can’t be used as the ID of a schedule.",
                correction: "The id '\(id)' is not valid. A schedule id has 1 to \(AgentDefinition.idCharacterLimit) "
                    + "characters of a-z, 0-9 and '-'. It does not start or end with '-', and it does not contain "
                    + "'--'. Use a different id.")
        case .alreadyExists(let id, let layer):
            TwoPartText(
                message: "The schedule “\(id)” already exists in the \(layer.rawValue) layer.",
                correction: "The schedule '\(id)' exists in the '\(layer.rawValue)' layer. To change it, "
                    + GroupCorrection.use("update(input: {id: \(GroupCorrection.quoted(id))})", in: Self.group))
        case .notFound(let id, let layer, let existsIn):
            TwoPartText(
                message: layer.map { "The schedule “\(id)” isn’t in the \($0.rawValue) layer." }
                    ?? "The schedule “\(id)” doesn’t exist.",
                correction: Self.notFoundCorrection(id: id, layer: layer, existsIn: existsIn))
        case .layerUnavailable(let layer):
            TwoPartText(
                message: "The \(layer.rawValue) layer isn’t available here.",
                correction: "The '\(layer.rawValue)' layer is not available here. Use a different layer.")
        default:
            notLocalTexts
        }
    }

    /// The texts of a schedule file that a sync engine did not download.
    private var notLocalTexts: TwoPartText {
        let id = if case .notLocal(let id) = self { id } else { "" }
        return TwoPartText(
            message: "The file of “\(id)” isn’t downloaded yet. Try again when it’s on this Mac.",
            correction: "The file of the schedule '\(id)' is not local yet: the sync engine has not downloaded it. "
                + "Try again when the file is local.")
    }

    /// The texts of a value or a file that the write cannot take.
    private var valueTexts: TwoPartText {
        switch self {
        case .uneditableFrontmatter(let id, let reason):
            TwoPartText(
                message: "The settings at the top of the file of “\(id)” can’t be changed, so nothing changed.",
                correction: "The frontmatter of the SCHEDULE.md of '\(id)' cannot change line by line, thus no file "
                    + "changed: \(reason) Correct the file, then try again.")
        case .invalidFile(let id, let findings):
            TwoPartText(
                message: "The schedule “\(id)” isn’t valid: \(findings.joined(separator: "; ")).",
                correction: "The schedule '\(id)' is not valid: \(findings.joined(separator: "; ")). No file "
                    + "changed. Correct the values that the findings name, then send the call again.")
        case .refusedSchedule(let value, let reason):
            TwoPartText(
                message: "“\(value)” can’t be used as the time of a schedule. \(reason)",
                correction: "The 'schedule' value '\(value)' is refused: \(reason) Give a different 'schedule'.")
        case .untilNotLater(let value):
            TwoPartText(
                message: "The end time \(value) has already passed, so the schedule would end right away.",
                correction: "The 'until' value '\(value)' is not later than now, thus the schedule would end at "
                    + "once. Give a later time, or remove 'until'.")
        case .ended(let id, let end, let timeZone):
            TwoPartText(
                message: "The schedule “\(id)” has ended, so it can’t be turned on.",
                correction: Self.endedCorrection(id: id, end: end, timeZone: timeZone))
        default:
            cannotRemoveTexts
        }
    }

    /// The texts of a key that an edit cannot remove.
    private var cannotRemoveTexts: TwoPartText {
        let (key, reason) = if case .cannotRemove(let key, let reason) = self { (key, reason) } else { ("", "") }
        return TwoPartText(
            message: "“\(key)” can’t be removed: \(reason).",
            correction: "The key '\(key)' cannot be removed: \(reason). Leave it out of the keys to remove.")
    }

    /// The texts of a tag change, of the Trash and of a failed file access.
    private var trashAndAccessTexts: TwoPartText {
        switch self {
        case .invalidTags(let error):
            TwoPartText(message: AgentWriterError.tagMessage(of: error), correction: error.message)
        case .fileFailed(let reason):
            TwoPartText(message: "The change couldn’t be saved.", correction: reason)
        case .notInTrash(let ids):
            TwoPartText(
                message: AgentWriterError.notInTrashMessage(ids: ids, noun: SchedulesAliases.schedule),
                correction: "No schedule with the id or the trash id "
                    + ids.map { "'\($0)'" }.joined(separator: Self.listSeparator) + " is in the Trash. "
                    + Trash.searchCorrective(group: Self.group))
        case .restoreBlocked(let id, let layer):
            TwoPartText(
                message: "The schedule “\(id)” is already in the \(layer.rawValue) layer, so nothing was restored.",
                correction: "The schedule '\(id)' is already in the '\(layer.rawValue)' layer, thus the restore "
                    + "changed nothing. Move that schedule to the Trash first, and then restore again. To move it, "
                    + GroupCorrection.use("trash(input: {id: \(GroupCorrection.quoted(id))})", in: Self.group))
        case .noTrashIDs:
            TwoPartText(
                message: "No schedules were chosen, so nothing was deleted.",
                correction: "The list of ids is empty, thus nothing was deleted. Give one id or more, or leave the ids "
                    + "out to delete each schedule in the Trash.")
        case .coordinationFailed(let reason):
            AgentWriterError.coordinationTexts(reason: reason)
        default:
            writeFailedTexts
        }
    }

    /// The texts of a write that the file system refused.
    private var writeFailedTexts: TwoPartText {
        let reason = if case .writeFailed(let reason) = self { reason } else { "" }
        return AgentWriterError.writeTexts(reason: reason)
    }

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
