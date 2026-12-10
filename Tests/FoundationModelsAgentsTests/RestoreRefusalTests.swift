import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
@testable import FoundationModelsRouter
import Testing
import ULID

/// Pins how the restore of a recorded child meets the refusals of Router 21a93adc.
///
/// - A restore of an id whose Move to Trash runs is refused with `trashedSession`. The runner
///   gives ``AgentRunRestoreError/sessionInTrash``: a permanent error, thus the claim ends as
///   lost, and the report lists the child as failed.
/// - A restore of an id that a different restore holds is refused with `liveSession`. The runner
///   gives ``AgentRunRestoreError/sessionRestoreInProgress``: a transient error, thus the claim
///   stays open for the restore that holds the id.
/// - A tag or a trash of an id while the runner restores it is refused with `liveSession`, and
///   the restore completes.
///
/// Gates hold the trash and the restore at the right point. No test waits for a time.
@Suite("The refusals of a restore that meets a trash or a different restore")
struct RestoreRefusalTests {
    /// The prompt of the first life of the child. It is also the key of the play.
    private static let firstPrompt = "restore-refusal-first-prompt"

    /// The final text of the restored life.
    private static let restoredText = "I went on after the refusal."

    /// The model that the `standard` slot of the restoring profile holds. It is not the recorded
    /// model, thus the restore writes `modelChanged` between the reservation of the id and its
    /// activation.
    private static let residentModel: ModelRef = "scripted/restore-refusal-resident"

    /// The person who moves a session to the Trash in these tests.
    private static let trasher = SessionMessageSender.user(clientID: "restore-refusal-client")

    /// The tag that a test adds while the restore holds the id.
    private static let heldTag = "held"

    /// The recorded child of `session`.
    ///
    /// - Parameter session: The session id of the child.
    /// - Returns: The child, with a recorded first prompt.
    private static func recordedChild(of session: ULID) -> RecordedChild {
        RecordedChild(
            sessionID: session, agentID: AgentRunTests.testWriter, agentName: nil, parentSessionId: ULID(),
            parentToolCallId: "restore-refusal-token", ended: nil, firstPrompt: firstPrompt)
    }

    /// The result of a restore of `child`.
    ///
    /// - Parameters:
    ///   - child: The recorded child.
    ///   - runner: The runner that restores it.
    /// - Returns: The run, or the error of the restore.
    private static func restoreResult(
        of child: RecordedChild, on runner: AgentRunner
    ) async -> Result<AgentRun, AgentRunRestoreError> {
        do {
            return .success(try await runner.restore(child))
        } catch {
            return .failure(error)
        }
    }

    // MARK: - A restore during a Move to Trash

    /// A Move to Trash of a live session whose cancel waits at a gate. While the gate is closed,
    /// the trash holds its mark on the id of the session.
    struct HeldTrash {
        /// The session that the trash moves to the Trash.
        let session: any RoutedSession

        /// The trash.
        let trash: Task<SessionSummary, any Error>

        /// The gate that holds the end of the cancel of the trash.
        let gate: ScriptedGate

        /// Opens the gate, waits for the end of the trash, and closes the session.
        func end() async {
            gate.open()
            _ = await trash.result
            await session.close()
        }
    }

    /// Starts a Move to Trash of a new session of `harness`, and waits until the trash waits for
    /// the end of its cancel. A signal of the test holds the signals of the session, thus the
    /// cancel of the trash waits for the gate.
    ///
    /// - Parameter harness: The harness whose router holds the session.
    /// - Returns: The held trash. Its gate is closed.
    /// - Throws: The `#require` failure when the session is not a `RoutedSessionActor`, or when
    ///   the trash ended before it waited for its cancel.
    private static func startHeldTrash(in harness: AgentRunHarness) async throws -> HeldTrash {
        let session = harness.profile.standard.makeSession(
            configuration: SessionConfiguration(
                inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace,
                correctiveRetryCap: AgentEnvironment.correctiveRetryCap, personNoticeSink: DroppingPersonNoticeSink()))
        let actor = try #require(session as? RoutedSessionActor)
        let gate = ScriptedGate()
        actor.submitSignal(SignalID()) { _ in try? await gate.wait() }
        let trash = Task { try await harness.router.sessionDirectory.trash(session.id, by: trasher) }
        let held = HeldTrash(session: session, trash: trash, gate: gate)
        let isWaiting = await waitUntilTheCancelIsAwaited(by: trash, on: actor.outputHub)
        if !isWaiting {
            await held.end()
        }
        try #require(isWaiting, "The trash ended before it waited for its cancel.")
        return held
    }

    /// Waits until a wait for a terminal event of `hub` runs (the trash waits for the end of its
    /// cancel), or until `trash` ends.
    ///
    /// - Parameters:
    ///   - trash: The trash.
    ///   - hub: The output hub of the session of the trash.
    /// - Returns: `true` when the trash waits for its cancel, `false` when it ended first.
    private static func waitUntilTheCancelIsAwaited(
        by trash: Task<SessionSummary, any Error>, on hub: SessionOutputHub
    ) async -> Bool {
        let ends = CallRecord<Bool>()
        Task {
            _ = await trash.result
            ends.add(true)
            hub.waiterChanges.signal()
        }
        _ = await hub.waiterChanges.waitUntil { hub.waiterCount > 0 || !ends.all.isEmpty }
        return hub.waiterCount > 0
    }

    /// What a restore during a held Move to Trash gave.
    struct RestoreDuringATrash {
        /// The error of the restore through ``AgentRunner/restore(_:prompt:deferStart:claiming:caller:)``.
        let error: AgentRunRestoreError?

        /// The child.
        let child: RecordedChild

        /// The record of the claim calls of the runner.
        let claims: CallRecord<RestoredRunFixture.ClaimCall>
    }

    /// Restores the session of a held Move to Trash as a child, then ends the trash.
    ///
    /// - Returns: The error of the restore, the child and the claim calls.
    /// - Throws: The error of the harness or of the held trash.
    private static func restoreDuringAHeldTrash() async throws -> RestoreDuringATrash {
        let harness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? harness.delete() }
        let held = try await startHeldTrash(in: harness)
        let (runner, claims) = RestoredRunFixture.makeRunner(harness)
        let child = recordedChild(of: held.session.id)

        let result = await restoreResult(of: child, on: runner)
        await held.end()
        if case .success(let run) = result {
            _ = await run.finalState()
        }
        let error: AgentRunRestoreError? = if case .failure(let error) = result { error } else { nil }
        return RestoreDuringATrash(error: error, child: child, claims: claims)
    }

    /// The production change that makes this test fail: a restore that wraps the
    /// `trashedSession` refusal of the Router as ``AgentRunRestoreError/sessionRestoreFailed(_:)``.
    @Test("a restore of a child whose session is in a Move to Trash is refused with sessionInTrash")
    func aRestoreDuringATrashIsRefused() async throws {
        let restore = try await Self.restoreDuringAHeldTrash()

        #expect(restore.error == .sessionInTrash)
    }

    /// The production change that makes this test fail: a refusal of a session in the Trash that
    /// is transient, thus the caller waits for a child that the user discards.
    @Test("a restore of a child whose session is in a Move to Trash ends the claim as lost")
    func aRestoreDuringATrashEndsTheClaimAsLost() async throws {
        let restore = try await Self.restoreDuringAHeldTrash()

        #expect(
            restore.claims.all == [
                RestoredRunFixture.ClaimCall(
                    caller: restore.child.parentSessionId, key: restore.child.startCallKey, outcome: .lost)
            ])
    }

    /// The production change that makes this test fail: a report that lists a child in a Move to
    /// Trash with another form than the form of each other child that does not restore.
    @Test("the restore report lists a child whose session is in a Move to Trash as failed, with the reason")
    func theReportListsAChildInATrashAsFailed() async throws {
        let harness = try await AgentRunHarness.make(script: ScriptedAgentScript([]))
        defer { try? harness.delete() }
        let held = try await Self.startHeldTrash(in: harness)
        let child = Self.recordedChild(of: held.session.id)
        var source = RestoreSource(directory: harness.router.sessionDirectory, recordingRoot: nil)
        source.recordedChildren = { $0 == child.parentSessionId ? [child] : [] }
        source.runStatuses = { _ in [:] }

        let report = await RestoredRunFixture.makeRunner(harness).runner.restoreInterrupted(
            of: child.parentSessionId, caller: nil, source: source)
        await held.end()

        #expect(
            report.failed == [
                FailedChild(
                    child: child,
                    cause: .failed(reason: String(describing: AgentRunRestoreError.sessionInTrash)))
            ])
    }

    // MARK: - A change of the id during a held restore

    /// A restore of a recorded child that waits at the gate of its recorder, after the Router
    /// reserved the id and before the session is live.
    struct HeldRestore {
        /// The harness that recorded the child, and whose scratch folder the test deletes.
        let recording: AgentRunHarness

        /// The copy of the harness that restores the child on ``residentModel``.
        let restoring: AgentRunHarness

        /// The recorder of ``restoring``. Its gate holds the restore.
        let recorder: KindHoldingRecorder

        /// The runner of ``restoring``.
        let runner: AgentRunner

        /// The record of the claim calls of ``runner``.
        let claims: CallRecord<RestoredRunFixture.ClaimCall>

        /// The recorded child.
        let child: RecordedChild

        /// The held restore.
        let restore: Task<Result<AgentRun, AgentRunRestoreError>, Never>

        /// The directory of the router that restores the child. It knows the recording root of
        /// the child.
        var directory: RouterSessionDirectory {
            restoring.router.sessionDirectory
        }

        /// Opens the gate, and gives the result of the restore and the final state of its run.
        ///
        /// - Returns: The result of the restore, and the final state of the restored run, or
        ///   `nil` when the restore failed.
        func release() async -> (restore: Result<AgentRun, AgentRunRestoreError>, final: AgentRunState?) {
            recorder.gate.open()
            let result = await restore.value
            guard case .success(let run) = result else { return (result, nil) }
            return (result, await run.finalState())
        }
    }

    /// Records a child that finished its first life, and starts its restore on a copy of the
    /// harness whose `standard` slot holds ``residentModel``. The call waits until the restore
    /// holds at its `modelChanged` record.
    ///
    /// - Returns: The held restore. The test calls ``HeldRestore/release()``, then deletes
    ///   ``HeldRestore/recording``.
    /// - Throws: The error of the harness or of the first life, or the `#require` failure when the
    ///   restore ended before it reached the gate.
    private static func startHeldRestore() async throws -> HeldRestore {
        let recording = try await AgentRunHarness.make(
            script: ScriptedAgentScript([
                ScriptedAgentPlay(key: firstPrompt, steps: [.finalText("first"), .finalText(restoredText)])
            ]))
        let original = try await recording.makeRunner().start(AgentRunTests.testWriter, prompt: firstPrompt)
        _ = try await original.result()
        let recorder = KindHoldingRecorder(base: await recording.router.recorder, holding: .modelChanged)
        let restoring = try await recording.withStandardModel(residentModel, recorder: recorder)
        let root = recording.sessionsDirectory
        await restoring.router.sessionDirectory.useRecordingRoots { [root] }
        let (runner, claims) = RestoredRunFixture.makeRunner(restoring, recordingRoot: root)
        let child = recordedChild(of: original.id)
        let restore = Task { await restoreResult(of: child, on: runner) }
        let held = HeldRestore(
            recording: recording, restoring: restoring, recorder: recorder, runner: runner, claims: claims,
            child: child, restore: restore)
        let isHeld = await recorder.gate.waitForArrival(orEndOf: restore)
        if !isHeld {
            _ = await held.release()
        }
        try #require(isHeld, "The restore ended before it reached the gate.")
        return held
    }

    /// What a second restore of a held child gave.
    struct SecondRestore {
        /// The error of the second restore.
        let error: AgentRunRestoreError?

        /// The claim calls of the runner when the second restore ended, while the first restore
        /// still held the id.
        let claims: [RestoredRunFixture.ClaimCall]
    }

    /// Restores a held child a second time on the same runner, then releases the first restore.
    ///
    /// - Returns: The error of the second restore, and the claim calls when it ended.
    /// - Throws: The error of ``startHeldRestore()``.
    private static func restoreAHeldChildAgain() async throws -> SecondRestore {
        let held = try await startHeldRestore()
        defer { try? held.recording.delete() }

        let second = await restoreResult(of: held.child, on: held.runner)
        let claims = held.claims.all
        _ = await held.release()
        if case .success(let run) = second {
            _ = await run.finalState()
        }
        let error: AgentRunRestoreError? = if case .failure(let error) = second { error } else { nil }
        return SecondRestore(error: error, claims: claims)
    }

    /// The production change that makes this test fail: a restore that wraps the `liveSession`
    /// refusal of the Router as ``AgentRunRestoreError/sessionRestoreFailed(_:)``.
    @Test("a restore of a child that a different restore holds is refused with sessionRestoreInProgress")
    func aSecondRestoreIsRefused() async throws {
        let second = try await Self.restoreAHeldChildAgain()

        #expect(second.error == .sessionRestoreInProgress)
    }

    /// The production change that makes this test fail: a refused second restore that ends the
    /// claim as lost, while the first restore owns the claim and completes it.
    @Test("a restore of a child that a different restore holds leaves the claim open")
    func aSecondRestoreLeavesTheClaimOpen() async throws {
        let second = try await Self.restoreAHeldChildAgain()

        #expect(second.claims.isEmpty)
    }

    /// What a change of the id of a held restore gave.
    struct ChangeDuringARestore {
        /// The id of the child.
        let id: ULID

        /// The error of the change, or `nil` when it did not throw.
        let changeError: (any Error)?

        /// The final state of the restored run, or `nil` when the restore failed.
        let final: AgentRunState?
    }

    /// Holds the restore of a child, does `change` on its id, and releases the restore.
    ///
    /// - Parameter change: A change of the record of the id in the directory of the restore.
    /// - Returns: The error of the change and the final state of the restored run.
    /// - Throws: The error of ``startHeldRestore()``.
    private static func changeDuringAHeldRestore(
        _ change: (RouterSessionDirectory, ULID) async throws -> Void
    ) async throws -> ChangeDuringARestore {
        let held = try await startHeldRestore()
        defer { try? held.recording.delete() }
        let id = held.child.sessionID

        var changeError: (any Error)?
        do {
            try await change(held.directory, id)
        } catch {
            changeError = error
        }
        let released = await held.release()
        return ChangeDuringARestore(id: id, changeError: changeError, final: released.final)
    }

    /// Holds the restore of a child, and adds a tag to its id.
    private static func tagDuringAHeldRestore() async throws -> ChangeDuringARestore {
        try await changeDuringAHeldRestore { directory, id in
            _ = try await directory.addTags([heldTag], to: id)
        }
    }

    /// Holds the restore of a child, and moves its id to the Trash.
    private static func trashDuringAHeldRestore() async throws -> ChangeDuringARestore {
        try await changeDuringAHeldRestore { directory, id in
            _ = try await directory.trash(id, by: trasher)
        }
    }

    /// The production change that makes this test fail: a Router whose tag of a recorded session
    /// does not check the reservation of a restore of the id.
    @Test("a tag of a child during its restore is refused with liveSession")
    func aTagDuringTheRestoreIsRefused() async throws {
        let during = try await Self.tagDuringAHeldRestore()

        #expect(during.changeError as? SessionDirectoryError == .liveSession(during.id))
    }

    /// The production change that makes this test fail: a restore that a refused tag of its id
    /// stops.
    @Test("the restore of a child completes after a refused tag of its id")
    func theRestoreCompletesAfterARefusedTag() async throws {
        let during = try await Self.tagDuringAHeldRestore()

        #expect(during.final == .finished(Self.restoredText))
    }

    /// The production change that makes this test fail: a Router whose trash of a recorded
    /// session does not check the reservation of a restore of the id.
    @Test("a trash of a child during its restore is refused with liveSession")
    func aTrashDuringTheRestoreIsRefused() async throws {
        let during = try await Self.trashDuringAHeldRestore()

        #expect(during.changeError as? SessionDirectoryError == .liveSession(during.id))
    }

    /// The production change that makes this test fail: a restore that a refused trash of its id
    /// stops.
    @Test("the restore of a child completes after a refused trash of its id")
    func theRestoreCompletesAfterARefusedTrash() async throws {
        let during = try await Self.trashDuringAHeldRestore()

        #expect(during.final == .finished(Self.restoredText))
    }
}
