import DotfolderWatchTestSupport
import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins ``AgentRegistry/addProjectLayer(_:)`` and ``AgentRegistry/removeProjectLayer(_:)``: the host
/// opens and closes a project folder, and the catalog of the agents, the schedule catalog, the
/// scheduler and the watch follow.
@Suite("Project layers that the host opens and closes")
struct ProjectLayerTests {
    /// A project layer with one schedule of this machine that fires each minute, and one agent.
    ///
    /// - Returns: The layer. The test deletes it.
    /// - Throws: The error of the file system.
    private static func makeProject() throws -> TemporaryLayer {
        try TemporaryLayer.make(holding: [
            ScheduleFixture.documentPath(): ScheduleFixture.text(ScheduleRunnerTests.minutely),
            AgentFolderFixture.documentPath(of: AgentFolderFixture.helperID):
                AgentFolderFixture.agentText(name: AgentFolderFixture.helperID)
        ])
    }

    @Test("an added project layer gives its schedule and its agent; a removed one takes them away")
    func catalogsFollowTheProjectLayers() async throws {
        let project = try Self.makeProject()
        defer { try? project.delete() }
        let setup = try await ScheduleRunnerTests.makeSetup(nil)

        try await setup.registry.addProjectLayer(project.root)
        let scheduleAfterAdd = setup.registry.scheduleCatalog().definition(named: ScheduleFixture.id)
        let agentAfterAdd = setup.registry.catalog().definition(named: AgentFolderFixture.helperID)
        try await setup.registry.removeProjectLayer(project.root)

        #expect(scheduleAfterAdd?.layer == .project)
        #expect(agentAfterAdd != nil)
        #expect(setup.registry.scheduleCatalog().definition(named: ScheduleFixture.id) == nil)
        #expect(setup.registry.catalog().definition(named: AgentFolderFixture.helperID) == nil)
        #expect(setup.registry.localLayers.map(\.source) == [.user])
        await setup.tearDown()
    }

    @Test("the scheduler fires the schedule of an added project layer; after the remove it does not, and keeps its record")
    func schedulerFollowsTheProjectLayers() async throws {
        let project = try Self.makeProject()
        defer { try? project.delete() }
        let setup = try await ScheduleRunnerTests.makeSetup(nil)
        try await setup.runner.start()
        // The runner follows each reload in its own pass, and a record of a new schedule is made at the time of
        // the pass that first sees it. The test waits for the change that each pass publishes, before it moves
        // the clock: the due time of the firing then does not depend on which task runs first.
        var changes = setup.runner.changes.makeAsyncIterator()

        try await setup.registry.addProjectLayer(project.root)
        _ = await changes.next()
        setup.clock.advance(by: ScheduleRunnerTests.minute)
        await setup.runner.tick()
        let statesAfterAdd = await setup.runner.states().map(\.id)
        let firingsAfterAdd = setup.starter.firings.count
        try await setup.registry.removeProjectLayer(project.root)
        _ = await changes.next()
        setup.clock.advance(by: ScheduleRunnerTests.minute)
        await setup.runner.tick()

        #expect(statesAfterAdd == [ScheduleFixture.id])
        #expect(firingsAfterAdd == 1)
        #expect(await setup.runner.states().isEmpty)
        #expect(setup.starter.firings.count == 1)
        #expect(await setup.store.record(of: ScheduleFixture.id) != nil)
        await setup.tearDown()
    }

    @Test("the watch of the registry follows an added and a removed project layer")
    func watchFollowsTheProjectLayers() async throws {
        let user = try TemporaryLayer.makeEmpty()
        defer { try? user.delete() }
        let project = try TemporaryLayer.makeEmpty()
        defer { try? project.delete() }
        let events = GivenDotfolderEvents()
        let registry = AgentRegistry(layers: [user.userLayer], watchService: events.service)
        try await registry.load()

        try await registry.addProjectLayer(project.root)
        let watchedAfterAdd = events.watchedFolderCount
        let watchesProject = events.newestStreamWatches(layerRoot: project.root)
        try await registry.removeProjectLayer(project.root)

        #expect(watchedAfterAdd == 2)
        #expect(watchesProject)
        #expect(events.watchedFolderCount == 1)
    }

    @Test("an add of a project layer that the registry holds already, and a remove of one that it does not, change nothing")
    func repeatedAddAndUnknownRemoveChangeNothing() async throws {
        let project = try Self.makeProject()
        defer { try? project.delete() }
        let other = try TemporaryLayer.makeEmpty()
        defer { try? other.delete() }
        let setup = try await ScheduleRunnerTests.makeSetup(nil)

        try await setup.registry.addProjectLayer(project.root)
        try await setup.registry.addProjectLayer(project.root)
        try await setup.registry.removeProjectLayer(other.root)

        #expect(setup.registry.localLayers.map(\.source) == [.user, .project])
        await setup.tearDown()
    }
}
