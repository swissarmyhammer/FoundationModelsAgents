import Foundation
import FoundationModelsExtras

/// The reason why `ScheduleWriter` refused or could not do a write.
///
/// Each case has a corrective ``message``: what is wrong, and what to do
/// next.
enum ScheduleWriterError: CoordinatedWriteError, Equatable {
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
    /// end from its record. Thus the corrective and the state of the
    /// scheduler do not disagree in front of a person.
    static let fileView = "The scheduler of each Mac decides the end from its own record of the schedule."

    /// The sentence of ``ended(id:end:timeZone:)`` that tells how a schedule
    /// becomes active again.
    static let reactivation = "An edit of 'until', 'count' or 'schedule' makes an ended schedule active again."

    /// The text for the caller: what is wrong, and what to do.
    var message: String {
        switch self {
        case .invalidID(let id):
            "The id '\(id)' is not valid. A schedule id has 1 to \(AgentDefinition.idCharacterLimit) characters "
                + "of a-z, 0-9 and '-'. It does not start or end with '-', and it does not contain '--'. "
                + "Use a different id."
        case .alreadyExists(let id, let layer):
            "The schedule '\(id)' exists in the '\(layer.rawValue)' layer. Use 'edit schedule' to change it."
        case .notFound(let id, let layer, let existsIn):
            Self.notFoundMessage(id: id, layer: layer, existsIn: existsIn)
        case .layerUnavailable(let layer):
            "The '\(layer.rawValue)' layer is not available here. Use a different layer."
        case .notLocal(let id):
            "The file of the schedule '\(id)' is not local yet: the sync engine has not downloaded it. "
                + "Try again when the file is local."
        case .uneditableFrontmatter(let id, let reason):
            "The frontmatter of the SCHEDULE.md of '\(id)' cannot change line by line, thus no file changed: "
                + "\(reason) Correct the file, then try again."
        case .invalidFile(let id, let findings):
            "The schedule '\(id)' is not valid: \(findings.joined(separator: "; "))."
        case .refusedSchedule(let value, let reason):
            "The 'schedule' value '\(value)' is refused: \(reason) Give a different 'schedule'."
        case .untilNotLater(let value):
            "The 'until' value '\(value)' is not later than now, thus the schedule would end at once. "
                + "Give a later time, or remove 'until'."
        case .ended(let id, let end, let timeZone):
            "The schedule '\(id)' cannot be turned on: its file shows that it has ended, because "
                + "\(end.reason(in: timeZone)). \(Self.fileView) \(Self.reactivation) \(Self.correction(of: end)) Use 'edit schedule' with it, and with "
                + "'enabled' true when the schedule is off."
        case .cannotRemove(let key, let reason):
            "The key '\(key)' cannot be removed: \(reason)."
        case .invalidTags(let error):
            error.message
        case .fileFailed(let message):
            message
        case .notInTrash(let ids):
            "No schedule with the id or the trash id \(ids.map { "'\($0)'" }.joined(separator: ", ")) is in the "
                + "Trash. Use 'list schedules' with the filter 'is:\(Trash.metadataKey)' to see the Trash."
        case .restoreBlocked(let id, let layer):
            "The schedule '\(id)' is already in the '\(layer.rawValue)' layer, thus the restore changed nothing. "
                + "Move that schedule to the Trash first, and then restore again."
        case .noTrashIDs:
            "The list of ids is empty, thus nothing was deleted. Give one id or more, or leave the ids out to "
                + "delete each schedule in the Trash."
        case .coordinationFailed(let reason):
            "The coordinated access to the file failed: \(reason). Try again."
        case .writeFailed(let reason):
            "The change to the file failed: \(reason). Make sure that the folder is writable, then try again."
        }
    }

    /// The shared code of the tags design (`CatalogTags.Code`) that the
    /// tool and the endpoint of the schedules give for this error:
    /// `UNEDITABLE_FILE` for a file that the line edit refuses, never mapped
    /// to `INVALID_SCHEDULE`; `INVALID_TAGS` for a refused tag change; and
    /// `FILE_FAILED` for a failed write of the shared write. `nil` for each
    /// other error.
    var sharedCode: String? {
        switch self {
        case .uneditableFrontmatter: CatalogTags.Code.uneditableFile
        case .invalidTags: CatalogTags.Code.invalidTags
        case .fileFailed: CatalogTags.Code.fileFailed
        case .invalidID, .alreadyExists, .notFound, .layerUnavailable, .notLocal, .invalidFile, .refusedSchedule,
            .untilNotLater, .ended, .cannotRemove, .notInTrash, .restoreBlocked, .noTrashIDs, .coordinationFailed,
            .writeFailed:
            nil
        }
    }

    /// Gives the edit that makes a schedule with this end active again.
    ///
    /// - Parameter end: The end.
    /// - Returns: The text, for the message of ``ended(id:end:timeZone:)``.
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

    /// Gives the text of `notFound`.
    ///
    /// - Parameters:
    ///   - id: The id of the schedule.
    ///   - layer: The target layer, or `nil` when the call names none.
    ///   - existsIn: Each write layer that holds the schedule.
    /// - Returns: The text. It names each layer that holds the schedule, thus
    ///   the caller can select the correct layer.
    private static func notFoundMessage(id: String, layer: AgentWriteLayer?, existsIn: [AgentWriteLayer]) -> String {
        guard let layer else {
            return "The schedule '\(id)' does not exist in the \(AgentWriteLayer.names(quotedWith: "'")) layer. "
                + "Use 'list schedules' to see the schedules, or use 'add schedule' to make it."
        }
        let missing = "The schedule '\(id)' does not exist in the '\(layer.rawValue)' layer."
        guard !existsIn.isEmpty else {
            return missing + " Use 'list schedules' to see the schedules, or use 'add schedule' to make it."
        }
        let layers = existsIn.map { "'\($0.rawValue)'" }.joined(separator: ", ")
        return missing + " It exists in these layers: \(layers). Use one of them, or leave out the layer."
    }
}
