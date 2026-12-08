import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the Trash of `AgentWriter`: `trash` moves the folder of an agent to
/// `<layer root>/.trash/agents/<ULID>/` with one rename, `restore` puts it
/// back, and `emptyTrash` deletes it for good (Extras `LayerTrash`).
@Suite("Agent writer Trash")
struct AgentWriterTrashTests {
    /// The id of the agent that each row writes.
    private static let id = AgentFolderFixture.helperID

    /// The text of the agent.
    private static let text = AgentFolderFixture.agentText(name: id)

    /// The time of the first trash of a row.
    private static let firstTrash = Date(timeIntervalSince1970: 1_000_000)

    /// The time of the second trash of a row, after the first one.
    private static let secondTrash = Date(timeIntervalSince1970: 2_000_000)

    /// The files of a layer that holds the agent in the folder form.
    private static let folderForm = [AgentFolderFixture.documentPath(of: id): text]

    /// The files of a layer that holds the agent in both forms.
    private static let bothForms = [
        AgentDocumentPath.of(id): text, AgentFolderFixture.documentPath(of: id): text
    ]

    /// The ids that the layer layout reserves.
    private static let reservedIDs = ["agents", "schedules"]

    // MARK: - trash

    @Test("trash moves the agent folder into the Trash of its layer")
    func trashMovesTheFolder() throws {
        let stack = try WriterStack.make(user: Self.folderForm)
        defer { stack.delete() }

        let copies = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)

        #expect(copies.map { try? String(contentsOf: $0.url.appending(path: AgentDocumentPath.documentName), encoding: .utf8) } == [Self.text])
    }

    @Test("trash leaves no folder at the place of the agent")
    func trashLeavesNoFolder() throws {
        let stack = try WriterStack.make(user: Self.folderForm)
        defer { stack.delete() }

        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)

        #expect(!FileManager.default.fileExists(atPath: stack.user.root.appending(path: Self.id).path))
    }

    @Test("trash moves each form of the agent in the layer")
    func trashMovesBothForms() throws {
        let stack = try WriterStack.make(user: Self.bothForms)
        defer { stack.delete() }

        let copies = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)

        #expect(Set(copies.map(\.entry.originalPath)) == [Self.id, "\(AgentDocumentPath.agentsFolderName)/\(Self.id)"])
    }

    @Test("after trash, the catalog has no definition of the agent")
    func trashLeavesNoDefinition() async throws {
        let stack = try WriterStack.make(user: Self.bothForms)
        defer { stack.delete() }

        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)

        #expect(try await stack.reloadedCatalog().definition(named: Self.id) == nil)
    }

    @Test("trash keeps the copy of the agent in a different layer")
    func trashKeepsOtherLayer() async throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }

        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.firstTrash)

        #expect(try await stack.reloadedSource(of: Self.id) == .user)
    }

    @Test("trash of default gives cannotRemoveDefault and changes no file")
    func trashOfDefaultFails() throws {
        let stack = try WriterStack.make(user: [
            AgentDocumentPath.documentName: AgentFolderFixture.agentText(name: AgentFolderFixture.displayName)
        ])
        defer { stack.delete() }

        try stack.expectNoChange(.cannotRemoveDefault) {
            try stack.writer.trash(id: AgentFolderFixture.defaultAgentID, layer: .user, at: Self.firstTrash).map(\.url)
        }
    }

    @Test("trash of an agent that is not in the target layer gives notFound")
    func trashOfMissingAgentFails() throws {
        let stack = try WriterStack.make(defaults: Self.folderForm)
        defer { stack.delete() }

        try stack.expectNoChange(.notFound(id: Self.id, layer: .user, existsIn: [.defaults])) {
            try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash).map(\.url)
        }
    }

    @Test("trash of a reserved id gives reservedID and changes no file", arguments: reservedIDs)
    func trashOfReservedIDFails(id: String) throws {
        let stack = try WriterStack.make(user: [AgentFolderFixture.documentPath(of: id): Self.text])
        defer { stack.delete() }

        try stack.expectNoChange(.reservedID(id)) {
            try stack.writer.trash(id: id, layer: .user, at: Self.firstTrash).map(\.url)
        }
    }

    // MARK: - the copies in the Trash

    @Test("the copies in the Trash are newest first")
    func copiesAreNewestFirst() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        let first = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        let second = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        let copies = try stack.writer.trashedCopies(in: nil)

        #expect(copies.map(\.trashID) == (second + first).map(\.trashID))
    }

    @Test("a copy in the Trash has the id of the agent and its layer")
    func copyHasIDAndLayer() throws {
        let stack = try WriterStack.make(project: [AgentDocumentPath.of(Self.id): Self.text])
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.firstTrash)

        let copies = try stack.writer.trashedCopies(in: nil)

        #expect(copies.map { "\($0.id) \($0.layer)" } == ["\(Self.id) project"])
    }

    @Test("the copies of one layer leave out the Trash of the other layer")
    func copiesOfOneLayer() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        let copies = try stack.writer.trashedCopies(in: .user)

        #expect(copies.map(\.layer) == [.user])
    }

    // MARK: - restore

    @Test("restore puts the agent back in its layer")
    func restorePutsTheAgentBack() async throws {
        let stack = try WriterStack.make(user: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)

        _ = try stack.writer.restore(id: Self.id, trashID: nil, layer: nil)

        #expect(try await stack.reloadedSource(of: Self.id) == .user)
    }

    @Test("restore with no trash id puts back the newest copy")
    func restoreTakesTheNewestCopy() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        let newest = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        let restored = try stack.writer.restore(id: Self.id, trashID: nil, layer: nil)

        #expect(restored.copy.trashID == newest.first?.trashID)
    }

    @Test("restore with a trash id in lower case puts back that copy")
    func restoreTakesTheGivenCopy() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        let older = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)
        let trashID = try #require(older.first?.trashID)

        let restored = try stack.writer.restore(id: Self.id, trashID: trashID.lowercased(), layer: nil)

        #expect(restored.copy.trashID == trashID)
    }

    @Test("restore with a layer puts back the newest copy of that layer")
    func restoreOfOneLayer() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        let restored = try stack.writer.restore(id: Self.id, trashID: nil, layer: .user)

        #expect(restored.copy.layer == .user)
    }

    @Test("a live agent in the layer of the copy refuses the restore, and no file changes")
    func restoreOverALiveAgentFails() throws {
        let stack = try WriterStack.make(user: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        _ = try stack.writer.add(id: Self.id, content: Self.text, layer: .user)

        try stack.expectNoChange(.restoreBlocked(id: Self.id, layer: .user)) {
            [try stack.writer.restore(id: Self.id, trashID: nil, layer: nil).url]
        }
    }

    @Test("a live agent in another layer does not refuse the restore")
    func restoreBesideAnotherLayer() async throws {
        let stack = try WriterStack.make(project: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.firstTrash)
        _ = try stack.writer.add(id: Self.id, content: Self.text, layer: .user)

        _ = try stack.writer.restore(id: Self.id, trashID: nil, layer: nil)

        #expect(try await stack.reloadedSource(of: Self.id) == .project)
    }

    @Test("restore of an id that is not in the Trash gives notInTrash")
    func restoreOfMissingCopyFails() throws {
        let stack = try WriterStack.make()
        defer { stack.delete() }

        try stack.expectNoChange(.notInTrash(ids: [Self.id])) {
            [try stack.writer.restore(id: Self.id, trashID: nil, layer: nil).url]
        }
    }

    // MARK: - emptyTrash

    @Test("emptyTrash with no ids deletes each copy in the Trash")
    func emptyTrashDeletesEachCopy() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        _ = try stack.writer.emptyTrash(ids: nil, layer: nil)

        #expect(try stack.writer.trashedCopies(in: nil).isEmpty)
    }

    @Test("emptyTrash gives the count of the deleted copies")
    func emptyTrashCountsTheCopies() throws {
        let stack = try WriterStack.make(user: Self.bothForms)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)

        let emptied = try stack.writer.emptyTrash(ids: nil, layer: nil)

        #expect(emptied.count == Self.bothForms.count)
    }

    @Test("emptyTrash with a trash id deletes only that copy")
    func emptyTrashOfOneCopy() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        let older = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        let newer = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        _ = try stack.writer.emptyTrash(ids: older.map(\.trashID), layer: nil)

        #expect(try stack.writer.trashedCopies(in: nil).map(\.trashID) == newer.map(\.trashID))
    }

    @Test("emptyTrash with an id deletes each copy of that agent")
    func emptyTrashOfOneAgent() throws {
        let stack = try WriterStack.make(user: Self.folderForm, project: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        let emptied = try stack.writer.emptyTrash(ids: [Self.id], layer: nil)

        #expect(emptied.deleted.map(\.id) == [Self.id, Self.id])
    }

    @Test("emptyTrash names each id that selects no copy")
    func emptyTrashNamesMissingIDs() throws {
        let stack = try WriterStack.make(user: Self.folderForm)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)

        let emptied = try stack.writer.emptyTrash(ids: [Self.id, "other"], layer: nil)

        #expect(emptied.missingIDs == ["other"])
    }

    @Test("emptyTrash of ids that select no copy gives notInTrash")
    func emptyTrashOfMissingIDsFails() throws {
        let stack = try WriterStack.make()
        defer { stack.delete() }

        #expect(throws: AgentWriterError.notInTrash(ids: ["other"])) {
            try stack.writer.emptyTrash(ids: ["other"], layer: nil)
        }
    }

    @Test("emptyTrash with an empty list of ids gives noTrashIDs")
    func emptyTrashOfNoIDsFails() throws {
        let stack = try WriterStack.make()
        defer { stack.delete() }

        #expect(throws: AgentWriterError.noTrashIDs) {
            try stack.writer.emptyTrash(ids: [], layer: nil)
        }
    }
}
