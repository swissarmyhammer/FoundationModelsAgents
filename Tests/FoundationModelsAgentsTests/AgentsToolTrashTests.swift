import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// The Trash of the `agents` tool: `trash agent` (aliases `remove`, `delete`,
/// `rm`, `del`), `restore agent` (aliases `untrash`, `putBack`), `empty trash`,
/// and `list agents` with `filter: "is:trashed"` (Extras
/// docs/SHARED-SURFACES.md).
@Suite("Agents tool Trash")
struct AgentsToolTrashTests {
    /// The id of the agent of each test.
    private static let id = "reviewer"

    /// The files of a layer that holds the agent.
    private static let agentFiles = [AgentFolderFixture.documentPath(of: id): AgentFolderFixture.agentText(name: id)]

    /// The filter of the Trash.
    private static let trashFilter = "is:\(Trash.metadataKey)"

    // MARK: - trash agent

    @Test("trash agent and each alias of its verb move the agent to the Trash", arguments: ["trash", "remove", "delete", "rm", "del"])
    func eachVerbMovesTheAgent(verb: String) async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }

        let answer = try await fixture.perform("\(verb) agent", ["id": Self.id])

        #expect(answer.hasPrefix("Moved the agent `\(Self.id)` from the user layer to the Trash"), "\(answer)")
    }

    @Test("the answer of trash agent names the copy of a lower layer that applies now")
    func trashNamesTheUncoveredCopy() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles, project: Self.agentFiles)
        defer { fixture.delete() }

        let answer = try await fixture.perform("trash agent", ["id": Self.id])

        #expect(answer.contains(AgentsToolWriteText.uncovered(id: Self.id, layer: .user)), "\(answer)")
    }

    // MARK: - restore agent

    @Test("restore agent and each alias of its verb put the agent back", arguments: ["restore", "untrash", "putBack"])
    func eachVerbRestoresTheAgent(verb: String) async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        _ = try await fixture.perform("trash agent", ["id": Self.id])

        let answer = try await fixture.perform("\(verb) agent", ["id": Self.id])

        #expect(answer.hasPrefix("Restored the agent `\(Self.id)` to the user layer"), "\(answer)")
    }

    @Test("restore agent over a live agent of the layer gives the corrective of the writer")
    func restoreOverALiveAgentGivesTheCorrective() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        _ = try await fixture.perform("trash agent", ["id": Self.id])
        _ = try await fixture.perform("add agent", ["id": Self.id, "description": "Again."])

        let answer = try await fixture.perform("restore agent", ["id": Self.id])

        #expect(answer == AgentWriterError.restoreBlocked(id: Self.id, layer: .user).toolAnswer)
    }

    // MARK: - empty trash

    @Test("empty trash deletes each agent in the Trash for good")
    func emptyTrashDeletesEachCopy() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        _ = try await fixture.perform("trash agent", ["id": Self.id])

        _ = try await fixture.perform("empty trash", [:])
        let answer = try await fixture.perform("restore agent", ["id": Self.id])

        #expect(answer == AgentWriterError.notInTrash(ids: [Self.id]).toolAnswer)
    }

    @Test("empty trash takes id as an alias of ids")
    func emptyTrashTakesID() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        _ = try await fixture.perform("trash agent", ["id": Self.id])

        let answer = try await fixture.harness.perform(
            arguments: GeneratedContent(json: #"{"op": "empty trash", "id": ["\#(Self.id)"]}"#))

        #expect(answer.hasPrefix("Deleted 1 item of the Trash for good"), "\(answer)")
    }

    // MARK: - The list and the search

    @Test("list agents with is:trashed names the trashed agent")
    func theTrashIsAList() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        _ = try await fixture.perform("trash agent", ["id": Self.id])

        let answer = try await fixture.perform("list agents", ["filter": Self.trashFilter])

        #expect(answer.contains("- \(Self.id) (in the Trash of the user layer, trash id `"), "\(answer)")
    }

    @Test("list agents with no filter leaves out the Trash")
    func thePlainListHidesTheTrash() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        _ = try await fixture.perform("trash agent", ["id": Self.id])

        let answer = try await fixture.perform("list agents", [:])

        #expect(!answer.contains("- \(Self.id)"), "\(answer)")
    }

    @Test("search agents with a query that names trashed gives the corrective of the Trash, with the list of the group agents")
    func aSearchOfTheTrashGivesTheCorrective() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }

        let answer = try await fixture.harness.call("search agents", ["query": Self.trashFilter])

        #expect(ToolErrorAnswer(answer)?.correction == Trash.searchCorrective(group: "agents"), "\(answer)")
    }
}
