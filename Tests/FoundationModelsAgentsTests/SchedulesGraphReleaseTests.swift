import Testing

@testable import FoundationModelsAgents

/// Pins that the task of the `schedules` endpoint that follows the changes
/// does not keep the scheduler and the feed of a released endpoint.
///
/// A test keeps only weak references to them, thus a task that holds one
/// shows as a reference that is not `nil`. No test waits on a time.
@Suite("The release of the schedules endpoint")
struct SchedulesGraphReleaseTests {
    /// A store of schedule records that holds each save at a gate, also when
    /// the task that waits for the save is cancelled. Thus a test keeps a
    /// pass of the scheduler in operation.
    private struct HoldingStore: ScheduleStateStore {
        /// The gate that holds each save.
        let gate = ScriptedGate()

        /// Gives no record.
        func load() -> [ScheduleRecord] {
            []
        }

        /// Holds the save of `record` until the gate opens.
        func save(_ record: ScheduleRecord) async {
            await gate.waitThroughCancel()
        }

        /// Deletes nothing: the store keeps no record.
        func delete(_ ids: [String]) {}
    }

    /// A `schedules` endpoint whose scheduler only the endpoint holds.
    private struct Subject {
        /// The user layer of the registry. It starts empty.
        let layer: TemporaryLayer

        /// The registry of the scheduler.
        let registry: AgentRegistry

        /// The endpoint. A test sets it to `nil` to release it.
        var graph: SchedulesGraph?

        /// The scheduler of the endpoint. It is not started.
        weak var runner: ScheduleRunner?

        /// The feed of the endpoint.
        weak var feed: SchedulesGraphFeed?

        /// Makes the endpoint over a scheduler of an empty layer.
        ///
        /// - Parameter store: The store of the records of the scheduler.
        /// - Returns: The subject. The test calls ``delete()``.
        /// - Throws: The error of the file system, of the load, or of the
        ///   schema build.
        static func make(store: any ScheduleStateStore) async throws -> Subject {
            let layer = try TemporaryLayer.makeEmpty()
            let registry = AgentRegistry(layers: [layer.userLayer], watchService: nil)
            try await registry.load()
            let runner = ScheduleRunner(
                registry: registry, machine: SchedulesToolHarness.machine,
                machineName: SchedulesToolHarness.machineName, store: store, starter: RecordingFiringStarter(),
                clock: ManualScheduleClock(start: SchedulesToolHarness.start))
            let graph = try SchedulesGraph(runner: runner, machineName: SchedulesToolHarness.machineName)
            return Subject(layer: layer, registry: registry, graph: graph, runner: runner, feed: graph.feed)
        }

        /// Removes the folder of the subject.
        func delete() {
            try? layer.delete()
        }
    }

    @Test("a release of the endpoint frees the scheduler and the feed at once")
    func releaseFreesTheRunnerAndTheFeed() async throws {
        var subject = try await Subject.make(store: InMemoryScheduleStateStore())
        defer { subject.delete() }

        subject.graph = nil
        // The test reads the two references before it reports one, thus no report comes between the reads.
        let isRunnerFreed = subject.runner == nil
        let isFeedFreed = subject.feed == nil

        #expect(isRunnerFreed)
        #expect(isFeedFreed)
    }

    @Test("a release of the endpoint frees the feed while the follow task waits for a pass of the scheduler")
    func releaseFreesTheFeedDuringAPass() async throws {
        let store = HoldingStore()
        var subject = try await Subject.make(store: store)
        defer { subject.delete() }
        try await subject.runner?.start()
        try subject.layer.write(
            ScheduleFixture.text(SchedulesToolHarness.ownLines), at: ScheduleFixture.documentPath())
        // The reload makes a pass, which saves the record of the new schedule. The store holds the
        // save, thus the pass does not end, and a cancel does not end the wait of the follow task.
        try await subject.registry.reload()
        await store.gate.waitForArrival()

        subject.graph = nil
        let isFeedFreed = subject.feed == nil

        #expect(isFeedFreed)
        let runner = subject.runner
        store.gate.open()
        await runner?.stop()
    }
}
