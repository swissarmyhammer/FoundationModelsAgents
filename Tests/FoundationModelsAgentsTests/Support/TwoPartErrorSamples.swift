import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras

/// One value of each case of each error of the package that a person or a
/// model reads, for the checks of the two-part error (Extras
/// `docs/SHARED-SURFACES.md`, "The two-part error").
///
/// A new case of an error type must have a value here. The check of a
/// person text then reads its message, thus a new text cannot name an
/// operation or a field.
enum TwoPartErrorSamples {
    /// The id of the item in each sample.
    private static let id = "reviewer"

    /// A second id, for a sample with two ids.
    private static let otherID = "coder"

    /// The reason in each sample that holds the reason of a lower layer.
    private static let reason = "the folder is not writable"

    /// The file in each sample that names a file.
    private static let file = "/tmp/layer/reviewer/AGENT.md"

    /// The seconds from 1970 to the time of each sample that holds a time:
    /// a fixed time in January 2027, thus each run gives the same texts.
    private static let secondsSince1970: TimeInterval = 1_800_000_000

    /// The time of each sample that holds a time.
    private static let time = Date(timeIntervalSince1970: secondsSince1970)

    /// The text of a time in the past, for each sample of a time that a
    /// schedule refuses.
    private static let pastTime = "2020-01-01T00:00:00Z"

    /// The count of the sample of a count that a schedule reached.
    private static let firingCount = 3

    /// The samples of ``AgentWriterError``, by name.
    static let agentWriter: [String: AgentWriterError] = [
        "AgentWriterError.invalidID": .invalidID("Bad_ID"),
        "AgentWriterError.reservedID": .reservedID("skills"),
        "AgentWriterError.alreadyExists": .alreadyExists(id: id, layer: .user),
        "AgentWriterError.notFound": .notFound(id: id, layer: .user, existsIn: []),
        "AgentWriterError.notFound.elsewhere": .notFound(id: id, layer: .project, existsIn: [.user]),
        "AgentWriterError.readOnly": .readOnly(id),
        "AgentWriterError.readOnlyTrash": .readOnlyTrash(id),
        "AgentWriterError.invalidLayer": .invalidLayer("global"),
        "AgentWriterError.unsafeDocument": .unsafeDocument("../notes.md"),
        "AgentWriterError.contentWithFields": .contentWithFields,
        "AgentWriterError.pathWithoutContent": .pathWithoutContent,
        "AgentWriterError.missingDescription": .missingDescription,
        "AgentWriterError.unreadableFrontmatter": .unreadableFrontmatter(id),
        "AgentWriterError.uneditableFrontmatter": .uneditableFrontmatter(id: id, reason: reason),
        "AgentWriterError.invalidFile": .invalidFile(id: id, findings: ["the description is empty"]),
        "AgentWriterError.invalidTags.inBothLists": .invalidTags(.inBothLists(tag: "review")),
        "AgentWriterError.invalidTags.empty": .invalidTags(.empty(tag: "")),
        "AgentWriterError.contentWithTags": .contentWithTags,
        "AgentWriterError.readOnlyFileTag": .readOnlyFileTag(id: id, tag: "review"),
        "AgentWriterError.nestedTag": .nestedTag(file: file),
        "AgentWriterError.noFactsFile": .noFactsFile(id),
        "AgentWriterError.uneditableFactsFile": .uneditableFactsFile(file: file, reason: reason),
        "AgentWriterError.fileFailed": .fileFailed(reason),
        "AgentWriterError.cannotRemoveDefault": .cannotRemoveDefault,
        "AgentWriterError.layerUnavailable": .layerUnavailable(.project),
        "AgentWriterError.notInTrash": .notInTrash(ids: [id]),
        "AgentWriterError.notInTrash.two": .notInTrash(ids: [id, otherID]),
        "AgentWriterError.restoreBlocked": .restoreBlocked(id: id, layer: .user),
        "AgentWriterError.noTrashIDs": .noTrashIDs,
        "AgentWriterError.coordinationFailed": .coordinationFailed(reason),
        "AgentWriterError.writeFailed": .writeFailed(reason),
    ]

    /// The samples of ``ScheduleWriterError``, by name.
    static let scheduleWriter: [String: ScheduleWriterError] = [
        "ScheduleWriterError.invalidID": .invalidID("Bad_ID"),
        "ScheduleWriterError.alreadyExists": .alreadyExists(id: id, layer: .user),
        "ScheduleWriterError.notFound": .notFound(id: id, layer: nil, existsIn: []),
        "ScheduleWriterError.notFound.layer": .notFound(id: id, layer: .user, existsIn: []),
        "ScheduleWriterError.notFound.elsewhere": .notFound(id: id, layer: .project, existsIn: [.user]),
        "ScheduleWriterError.layerUnavailable": .layerUnavailable(.project),
        "ScheduleWriterError.notLocal": .notLocal(id),
        "ScheduleWriterError.uneditableFrontmatter": .uneditableFrontmatter(id: id, reason: reason),
        "ScheduleWriterError.invalidFile": .invalidFile(id: id, findings: ["the prompt is empty"]),
        "ScheduleWriterError.refusedSchedule": .refusedSchedule(value: pastTime, reason: "It is past."),
        "ScheduleWriterError.untilNotLater": .untilNotLater(pastTime),
        "ScheduleWriterError.ended.oneTime": .ended(id: id, end: .oneTimePassed(time), timeZone: .gmt),
        "ScheduleWriterError.ended.until": .ended(id: id, end: .untilPassed(time), timeZone: .gmt),
        "ScheduleWriterError.ended.count": .ended(id: id, end: .countReached(firingCount), timeZone: .gmt),
        "ScheduleWriterError.ended.noNext": .ended(id: id, end: .noNextFiring, timeZone: .gmt),
        "ScheduleWriterError.cannotRemove": .cannotRemove(key: "schedule", reason: "a schedule must have one"),
        "ScheduleWriterError.invalidTags": .invalidTags(.inBothLists(tag: "review")),
        "ScheduleWriterError.fileFailed": .fileFailed(reason),
        "ScheduleWriterError.notInTrash": .notInTrash(ids: [id]),
        "ScheduleWriterError.restoreBlocked": .restoreBlocked(id: id, layer: .user),
        "ScheduleWriterError.noTrashIDs": .noTrashIDs,
        "ScheduleWriterError.coordinationFailed": .coordinationFailed(reason),
        "ScheduleWriterError.writeFailed": .writeFailed(reason),
    ]

    /// The samples of the errors of the endpoints, by name.
    static let endpoints: [String: any Error] = [
        "AgentsGraphError.catalogNotLoaded": AgentsGraphError.catalogNotLoaded,
        "AgentsGraphError.runnerNotAvailable": AgentsGraphError.runnerNotAvailable,
        "AgentsGraphWriteError.layerReadOnly": AgentsGraphWriteError.layerReadOnly(.defaults),
        "AgentsGraphWriteError.invalidLayer": AgentsGraphWriteError.invalidLayer("global"),
        "AgentsGraphWriteError.notLoaded": AgentsGraphWriteError.notLoaded(id: id),
        "SchedulesGraphError.catalogNotLoaded": SchedulesGraphError.catalogNotLoaded,
        "SchedulesGraphError.notLoaded": SchedulesGraphError.notLoaded(id: id),
    ]

    /// The agents that a sample of a refusal names as the agents that a
    /// caller can start.
    private static let available = [otherID]

    /// The samples of the refusals of a work check of the `agents` tool, by
    /// name.
    static let work: [String: any Error] = [
        "AgentWorkRefusal.blankPrompt": AgentWorkRefusal.invalid(AgentsToolText.blankPrompt),
        "AgentWorkRefusal.blankMessage": AgentWorkRefusal.invalid(AgentsToolText.blankMessage),
        "AgentWorkRefusal.missingFolder": AgentWorkRefusal.invalid(
            AgentsToolText.missingFolder(URL(filePath: "/tmp/missing", directoryHint: .isDirectory))),
        "AgentWorkRefusal.stopped": AgentWorkRefusal(kind: .runnerNotAvailable, texts: AgentsToolText.stopped),
        "AgentWorkRefusal.atDepthLimit": AgentWorkRefusal.invalid(AgentsToolText.atDepthLimit(maxDepth: 1)),
        "AgentWorkRefusal.unknownAgent": AgentWorkRefusal.notFound(
            AgentsToolText.unknownAgent(id, available: available)),
        "AgentWorkRefusal.disabledAgent": AgentWorkRefusal.invalid(
            AgentsToolText.disabledAgent(id, available: available)),
        "AgentWorkRefusal.notPermitted": AgentWorkRefusal.invalid(
            AgentsToolText.notPermitted(id, available: available)),
        "AgentWorkRefusal.ownAgent": AgentWorkRefusal.invalid(AgentsToolText.ownAgent(id, available: available)),
        "AgentWorkRefusal.ownRun": AgentWorkRefusal.invalid(AgentsToolText.ownRun("01RUN")),
        "AgentWorkRefusal.runEnded": AgentWorkRefusal.invalid(AgentsToolText.runEnded(id: "01RUN", state: .running)),
        "AgentWorkRefusal.unknownRun": AgentWorkRefusal.notFound(AgentsToolText.unknownRun("01RUN", ids: [])),
        "AgentWorkRefusal.unknownRun.ids": AgentWorkRefusal.notFound(
            AgentsToolText.unknownRun("01RUN", ids: ["01OTHER"])),
        "AgentWorkRefusal.pendingCallOfAnotherTool": AgentWorkRefusal.notFound(
            AgentsToolText.pendingCallOfAnotherTool("01CALL", tool: "code")),
        "AgentWorkRefusal.noCaller": AgentWorkRefusal.invalid(AgentsToolText.noCaller),
        "AgentWorkRefusal.callerNotReachable": AgentWorkRefusal.invalid(AgentsToolText.callerNotReachable),
        "SessionAgentRefusal.notUserInvocable": SessionAgentRefusal(
            id: id, cause: .notUserInvocable, texts: AgentsToolText.notUserInvocableAgent(id, available: available)),
    ]

    /// The samples of the refusals of a tool that have no error type of their
    /// own, by name.
    static let tools: [String: any Error] = [
        "AgentsToolRefusal.onASchedule": AgentsToolRefusal.unknownOperation(
            AgentsToolText.onASchedule(op: "add schedule")),
        "AgentsToolRefusal.conflictingAgentNames": AgentsToolRefusal.invalid(
            AgentsToolText.conflictingAgentNames(id, otherID)),
        "AgentsToolRefusal.otherAgentOfRun": AgentsToolRefusal.invalid(
            AgentsToolText.otherAgentOfRun("01RUN", of: id, named: otherID, ids: ["01RUN"])),
        "AgentsToolRefusal.agentNotFound": AgentsToolText.agentNotFound(id, ids: [otherID]),
        "AgentsToolRefusal.blankQuery.agents": AgentsToolText.blankQuery,
        "AgentsToolRefusal.blankQuery.schedules": SchedulesToolText.blankQuery,
        "AgentSearchRefusal.trashIsAList": AgentSearchRefusal.trashIsAList(group: GroupCorrection.agents),
        "ScheduleInputRefusal.unknownMachine": ScheduleInputRefusal.unknownMachine("Studio"),
        "ScheduleInputRefusal.invalidLayer": ScheduleInputRefusal.invalidLayer("global"),
        "ScheduleInputRefusal.notLoaded": ScheduleInputRefusal.notLoaded(
            id: id, reason: "the file has no schedule key", file: "/tmp/layer/reviewer/SCHEDULE.md"),
        "ScheduleStartRefusal.running": ScheduleStartRefusal.running(id: id, runID: "01RUN"),
        "ScheduleStartRefusal.ended": ScheduleStartRefusal.ended(id: id, reason: "its schedule has no next firing"),
        "ScheduleStartRefusal.notRead": ScheduleStartRefusal.notRead(id: id),
        "ScheduleStartRefusal.notHere": ScheduleStartRefusal.notHere(
            id: id, place: ScheduleState.moveToThisMac(id: id)),
    ]

    /// The samples of the errors of a run, by name.
    static let runs: [String: any Error] = [
        "AgentRunEndError.notSaved": AgentRunEndError.notSaved(reason: reason)
    ]

    /// Each sample of this enum, by name.
    static var all: [String: any Error] {
        agentWriter.mapValues { $0 as any Error }
            .merging(scheduleWriter.mapValues { $0 as any Error }) { first, _ in first }
            .merging(endpoints) { first, _ in first }
            .merging(work) { first, _ in first }
            .merging(tools) { first, _ in first }
            .merging(runs) { first, _ in first }
    }

    /// The name of each sample, sorted.
    static var names: [String] {
        all.keys.sorted()
    }
}
