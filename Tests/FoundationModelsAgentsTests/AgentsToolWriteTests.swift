import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins the write operations of the `agents` tool (AG-9): `add agent`,
/// `edit agent` and `remove agent`, with the `layer` option.
///
/// Each test calls the tool outside a Router session over a `user < project`
/// stack in temporary folders. The registry does not watch its layers, thus
/// only the reload of the operation changes the catalog. A test of the
/// change events reads the change log of the registry through the `agents`
/// endpoint, as ``AgentsGraphChangesTests`` does.
@Suite("Agents tool write operations")
struct AgentsToolWriteTests {
    // MARK: - Constants

    /// The id of the agent that most tests write.
    private static let id = "reviewer"

    /// The description of the agent that a test writes.
    private static let newDescription = "Reviews a diff for the write tests."

    /// The text of a valid `AGENT.md` of ``id``.
    private static let agentText = AgentFolderFixture.agentText(name: id, description: newDescription)

    /// The text of a valid `AGENT.md` of ``id`` after an edit.
    private static let editedText = AgentFolderFixture.agentText(name: id, description: "Reviews the edited diff.")

    /// The text of an `AGENT.md` of ``id`` whose template does not parse.
    private static let brokenBodyText = AgentFolderFixture.agentText(name: id, body: "{% if tools %}Use the tools.")

    /// The text of an `AGENT.md` of ``id`` with no `description` key: the
    /// agent loads with a warning.
    private static let noDescriptionText = """
        ---
        name: \(id)
        ---

        \(AgentFolderFixture.body)
        """

    /// The text of an `AGENT.md` with no frontmatter: the agent does not
    /// load.
    private static let noFrontmatterText = "No frontmatter here."

    /// The text of a resource document of an agent.
    private static let notesText = "Notes of the agent."

    /// The path of a resource document, relative to the agent folder.
    private static let notesDocument = "notes.md"

    /// The body of the default agent after an edit.
    private static let editedDefaultBody = "You are the edited default agent."

    /// The body that a test writes as a separate field.
    private static let newBody = "You review each diff two times."

    /// The `model` value that a test writes.
    private static let model = "flash"

    /// The `color` value that a test writes.
    private static let color = "green"

    /// The prompt of the run that a test starts. It is also the key of its
    /// play.
    private static let prompt = "write-tests-run-key: review the diff"

    /// The final text of the run that a test starts.
    private static let finalText = "The diff is correct."

    /// The text between two parts of an answer.
    private static let partSeparator = "\n\n"

    /// The answer part of a write that does not change the catalog.
    private static let unchangedText = "The catalog did not change."

    /// The corrective of a `layer` value that is not a layer.
    private static let badLayerText = AgentWriterError.invalidLayer("global").toolAnswer

    /// A `layer` value that is not a layer.
    private static let badLayer = "global"

    /// The `layer` value of the user layer.
    private static let userLayer = AgentWriteLayer.user.rawValue

    /// The `layer` value of the project layer.
    private static let projectLayer = AgentWriteLayer.project.rawValue

    /// The files of a layer that holds a valid copy of ``id``.
    private static let agentFiles = [AgentFolderFixture.documentPath(of: id): agentText]

    /// The text of an `AGENT.md` with comments, quotes, a list and blank
    /// lines, which an edit of one key must keep.
    private static let commentedText = """
        ---
        # The reviewer of each diff.
        name: \(id)
        description: 'Reviews a diff for the write tests.'   # in single quotes

        color: blue  # the color of the row
        tools:
          - Read   # read only
          # one more tool later
        ---
        You review each diff.
        """

    /// Each verb alias of a write operation, with the first word of the
    /// answer of the operation that it names.
    private static let verbAliases: [(op: String, action: String)] = [
        ("delete agent", "Moved"),
        ("rm agent", "Moved"),
        ("del agent", "Moved"),
        ("create agent", "Added"),
        ("new agent", "Added"),
        ("update agent", "Edited"),
        ("change agent", "Edited")
    ]

    // MARK: - add agent

    @Test("add agent writes <user root>/<id>/AGENT.md, and the catalog holds the agent from the user layer")
    func addWritesTheUserLayer() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        _ = try await fixture.call("add agent", ["id": Self.id, "content": Self.agentText])

        #expect(try fixture.user.text(at: AgentFolderFixture.documentPath(of: Self.id)) == Self.agentText)
        #expect(fixture.registry.catalog().definition(named: Self.id)?.layer.source == .user)
    }

    @Test("add agent with the layer project writes <project root>/<id>/AGENT.md")
    func addWritesTheProjectLayer() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        _ = try await fixture.call("add agent", ["id": Self.id, "content": Self.agentText, "layer": Self.projectLayer])

        #expect(try fixture.project.text(at: AgentFolderFixture.documentPath(of: Self.id)) == Self.agentText)
        #expect(fixture.registry.catalog().definition(named: Self.id)?.layer.source == .project)
    }

    @Test("the answer of add agent names the file and the layer, then the diagnostics of the agent")
    func addAnswerNamesTheFileTheLayerAndTheDiagnostics() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let path = fixture.user.root.appendingPathComponent(AgentFolderFixture.documentPath(of: Self.id)).path

        let answer = try await fixture.call("add agent", ["id": Self.id, "content": Self.agentText])

        #expect(
            answer == "Added the agent `\(Self.id)` to the user layer: `\(path)`." + Self.partSeparator
                + "The agent `\(Self.id)` is in the catalog with no diagnostics.")
    }

    @Test("the answer of add agent with the layer project names the file and the project layer")
    func addToTheProjectLayerAnswerNamesTheProjectLayer() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let path = fixture.project.root.appendingPathComponent(AgentFolderFixture.documentPath(of: Self.id)).path

        let answer = try await fixture.call(
            "add agent", ["id": Self.id, "content": Self.agentText, "layer": Self.projectLayer])

        #expect(answer.hasPrefix("Added the agent `\(Self.id)` to the project layer: `\(path)`."))
    }

    @Test("start agent starts an agent that add agent wrote in the same session")
    func addThenStartStartsTheAgent() async throws {
        let fixture = try await WriteFixture.make(
            script: ScriptedAgentScript([ScriptedAgentPlay(key: Self.prompt, steps: [.finalText(Self.finalText)])]))
        defer { fixture.delete() }

        _ = try await fixture.call("add agent", ["id": Self.id, "content": Self.agentText])
        let answer = try await fixture.call("start agent", ["name": Self.id, "prompt": Self.prompt])
        let run = try #require(await fixture.harness.runner.runs(caller: nil).first)
        _ = try await run.result()

        #expect(answer == AgentsToolText.started(run))
    }

    @Test(
        "content with a new finding is refused with INVALID_AGENT and the finding, and changes no file",
        arguments: ["add agent", "edit agent"],
        [(noDescriptionText, "description"), (brokenBodyText, "endif"), (noFrontmatterText, "frontmatter")])
    func contentWithAFindingIsRefused(op: String, file: (text: String, cause: String)) async throws {
        let fixture = try await WriteFixture.make(user: op == "add agent" ? [:] : Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call(op, ["id": Self.id, "content": file.text])

        #expect(ToolErrorAnswer(answer)?.code == "INVALID_AGENT", "\(answer)")
        #expect(ToolErrorAnswer(answer)?.correction?.contains(file.cause) == true, "\(answer)")
        #expect(try fixture.snapshot() == before)
    }

    @Test("a finding that the file had before does not stop an edit, and the answer gives it")
    func anOldFindingDoesNotStopAnEdit() async throws {
        let document = AgentFolderFixture.documentPath(of: Self.id)
        let fixture = try await WriteFixture.make(user: [document: Self.noDescriptionText])
        defer { fixture.delete() }
        let edited = Self.noDescriptionText + Self.newBody

        let answer = try await fixture.call("edit agent", ["id": Self.id, "content": edited])
        let diagnostic = try #require(
            fixture.registry.catalog().diagnostics.first { $0.agent == Self.id && $0.code == .missingDescription })

        #expect(answer.hasSuffix("- WARNING \(diagnostic.code.rawValue): \(diagnostic.message)"))
        #expect(try fixture.user.text(at: document) == edited)
    }

    @Test("add agent takes agent as an alias of id")
    func addTakesTheAgentAlias() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        _ = try await fixture.call("add agent", ["agent": Self.id, "content": Self.agentText])

        #expect(fixture.registry.catalog().definition(named: Self.id) != nil)
    }

    @Test("add agent with an id and an agent that differ gives the conflict corrective, and writes no file")
    func addWithConflictingIDsGivesTheCorrective() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call(
            "add agent", ["id": Self.id, "agent": AgentFolderFixture.helperID, "content": Self.agentText])

        let refusal = ToolErrorAnswer(answer)
        #expect(refusal?.code == AgentsAliases.agent.errorCodes.invalid)
        #expect(refusal?.message == "The request names two agents, “reviewer” and “helper”.")
        #expect(
            refusal?.correction
                == "The call names two agents, reviewer and helper. Give the agent one time, in the id field.")
        #expect(try fixture.snapshot() == before)
    }

    // MARK: - edit agent

    @Test("edit agent of default changes the root AGENT.md of the user layer, and the runner gives the new instructions")
    func editDefaultChangesTheDefaultInstructions() async throws {
        let fixture = try await WriteFixture.make(user: [
            AgentDocumentPath.documentName: AgentFolderFixture.agentText(name: AgentFolderFixture.displayName)
        ])
        defer { fixture.delete() }

        _ = try await fixture.call(
            "edit agent",
            [
                "id": AgentCatalog.defaultAgentID,
                "content": AgentFolderFixture.agentText(
                    name: AgentFolderFixture.displayName, body: Self.editedDefaultBody)
            ])
        let instructions = try #require(try await fixture.harness.runner.defaultAgentInstructions())

        #expect(instructions.body.contains(Self.editedDefaultBody))
    }

    @Test("edit agent of a resource document writes it, and says that the catalog did not change")
    func editOfAResourceDocumentSaysTheCatalogDidNotChange() async throws {
        let fixture = try await WriteFixture.make(user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }

        let answer = try await fixture.call(
            "edit agent", ["id": Self.id, "path": Self.notesDocument, "content": Self.notesText])

        #expect(try fixture.user.text(at: "\(Self.id)/\(Self.notesDocument)") == Self.notesText)
        #expect(answer.hasSuffix(Self.partSeparator + Self.unchangedText))
    }

    @Test("edit agent with the same text says that the catalog did not change")
    func editWithTheSameTextSaysTheCatalogDidNotChange() async throws {
        let fixture = try await WriteFixture.make(user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }

        let answer = try await fixture.call("edit agent", ["id": Self.id, "content": Self.agentText])

        #expect(answer.hasSuffix(Self.partSeparator + Self.unchangedText))
    }

    @Test("edit agent of a copy that a higher layer hides names the layer that wins")
    func editOfAHiddenCopyNamesTheWinningLayer() async throws {
        let fixture = try await WriteFixture.make(
            user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText],
            project: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }

        let answer = try await fixture.call(
            "edit agent", ["id": Self.id, "content": Self.editedText, "layer": Self.userLayer])

        #expect(answer.hasSuffix("The catalog did not change: the copy in the project layer wins."))
    }

    @Test("edit agent with the layer project changes the project copy, and the user copy stays")
    func editOfTheProjectLayerChangesOnlyTheProjectCopy() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles, project: Self.agentFiles)
        defer { fixture.delete() }
        let document = AgentFolderFixture.documentPath(of: Self.id)

        _ = try await fixture.call(
            "edit agent", ["id": Self.id, "content": Self.editedText, "layer": Self.projectLayer])

        #expect(try fixture.project.text(at: document) == Self.editedText)
        #expect(try fixture.user.text(at: document) == Self.agentText)
    }

    @Test("the answer of edit agent with the layer project names the file and the project layer")
    func editOfTheProjectLayerAnswerNamesTheProjectLayer() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles, project: Self.agentFiles)
        defer { fixture.delete() }
        let path = fixture.project.root.appendingPathComponent(AgentFolderFixture.documentPath(of: Self.id)).path

        let answer = try await fixture.call(
            "edit agent", ["id": Self.id, "content": Self.editedText, "layer": Self.projectLayer])

        #expect(answer.hasPrefix("Edited the agent `\(Self.id)` in the project layer: `\(path)`."))
    }

    // MARK: - Separate fields

    @Test("add agent with separate fields writes them, and the id is the name to show")
    func addWithFieldsWritesTheFile() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.call(
            "add agent",
            [
                "id": Self.id, "description": Self.newDescription, "model": Self.model, "color": Self.color,
                "body": Self.newBody
            ])
        let definition = try #require(fixture.registry.catalog().definition(named: Self.id))

        #expect(answer.hasPrefix("Added the agent `\(Self.id)`"), "\(answer)")
        #expect(definition.name == Self.id)
        #expect(definition.description == Self.newDescription)
        #expect(definition.model == Self.model)
        #expect(definition.color == Self.color)
        #expect(definition.body.contains(Self.newBody))
    }

    @Test(
        "add agent with enabled makes an agent with that state, and with no enabled the agent is on",
        arguments: [("", true), (#", "enabled": true"#, true), (#", "enabled": false"#, false)])
    func addTakesEnabled(field: String, isEnabled: Bool) async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let payload = #"{"op": "add agent", "id": "\#(Self.id)", "description": "\#(Self.newDescription)"\#(field)}"#

        let answer = try await fixture.harness.tool.call(arguments: GeneratedContent(json: payload))
        let definition = try #require(fixture.registry.catalog().definition(named: Self.id))

        #expect(answer.hasPrefix("Added the agent `\(Self.id)`"), "\(answer)")
        #expect(definition.isEnabled == isEnabled)
    }

    @Test("add agent with content and enabled gives INVALID_AGENT, and writes no file")
    func addWithContentAndEnabledIsRefused() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let before = try fixture.snapshot()
        let payload = #"{"op": "add agent", "id": "\#(Self.id)", "content": "text", "enabled": false}"#

        let answer = try await fixture.harness.tool.call(arguments: GeneratedContent(json: payload))

        #expect(answer == AgentWriterError.contentWithFields.toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test("add agent of default takes name for the name to show")
    func addOfDefaultWritesTheDisplayName() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        _ = try await fixture.call(
            "add agent",
            [
                "id": AgentCatalog.defaultAgentID, "name": AgentFolderFixture.displayName,
                "description": Self.newDescription
            ])

        let definition = fixture.registry.catalog().definition(named: AgentCatalog.defaultAgentID)
        #expect(definition?.name == AgentFolderFixture.displayName)
    }

    @Test("edit agent with one separate field changes it, and the other fields and the body stay")
    func editWithAFieldChangesOnlyTheField() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }

        let answer = try await fixture.call("edit agent", ["id": Self.id, "color": Self.color])
        let definition = try #require(fixture.registry.catalog().definition(named: Self.id))

        #expect(answer.hasPrefix("Edited the agent `\(Self.id)`"), "\(answer)")
        #expect(definition.color == Self.color)
        #expect(definition.description == Self.newDescription)
        #expect(definition.body.contains(AgentFolderFixture.body))
    }

    @Test("edit agent with enabled turns the agent off, and on again, as disable agent and enable agent do")
    func editTakesEnabled() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        let edit = #"{"op": "edit agent", "id": "\#(Self.id)", "enabled": "#

        let answer = try await fixture.harness.tool.call(arguments: GeneratedContent(json: edit + "false}"))
        let isOffAfterTheFirstEdit = fixture.registry.catalog().definition(named: Self.id)?.isEnabled == false
        _ = try await fixture.harness.tool.call(arguments: GeneratedContent(json: edit + "true}"))

        #expect(answer.hasPrefix("Edited the agent `\(Self.id)`"), "\(answer)")
        #expect(isOffAfterTheFirstEdit)
        #expect(fixture.registry.catalog().definition(named: Self.id)?.isEnabled == true)
    }

    @Test("edit agent with content and enabled gives INVALID_AGENT, and writes no file")
    func editWithContentAndEnabledIsRefused() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()
        let payload = #"{"op": "edit agent", "id": "\#(Self.id)", "content": "text", "enabled": false}"#

        let answer = try await fixture.harness.tool.call(arguments: GeneratedContent(json: payload))

        #expect(answer == AgentWriterError.contentWithFields.toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test("an edit of one key leaves each other byte of the file as it was")
    func editOfOneKeyKeepsEachOtherByte() async throws {
        let path = AgentFolderFixture.documentPath(of: Self.id)
        let fixture = try await WriteFixture.make(user: [path: Self.commentedText])
        defer { fixture.delete() }

        _ = try await fixture.call("edit agent", ["id": Self.id, "color": Self.color])

        #expect(
            try fixture.user.text(at: path)
                == Self.commentedText.replacingOccurrences(of: "color: blue", with: "color: \(Self.color)"))
    }

    @Test("an edit of a file with no frontmatter adds the fences and the key, and the text stays as the body")
    func editOfAFileWithNoFrontmatterAddsTheFences() async throws {
        let path = AgentFolderFixture.documentPath(of: Self.id)
        let fixture = try await WriteFixture.make(user: [path: Self.noFrontmatterText])
        defer { fixture.delete() }

        _ = try await fixture.call("edit agent", ["id": Self.id, "color": Self.color])

        #expect(try fixture.user.text(at: path) == "---\ncolor: \(Self.color)\n---\n\(Self.noFrontmatterText)")
    }

    @Test("edit agent with the body changes it, and the description stays")
    func editWithTheBodyChangesOnlyTheBody() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }

        _ = try await fixture.call("edit agent", ["id": Self.id, "body": Self.newBody])
        let definition = try #require(fixture.registry.catalog().definition(named: Self.id))

        #expect(definition.body.contains(Self.newBody))
        #expect(definition.description == Self.newDescription)
    }

    @Test(
        "edit agent with a separate field that breaks the file is refused, and changes no file",
        arguments: [("description", ""), ("body", "{% if tools %}")])
    func editWithAFieldThatBreaksTheFileIsRefused(field: String, value: String) async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call("edit agent", ["id": Self.id, field: value])

        #expect(ToolErrorAnswer(answer)?.code == "INVALID_AGENT", "\(answer)")
        #expect(ToolErrorAnswer(answer)?.correction?.hasPrefix("The agent '\(Self.id)' is not valid") == true, "\(answer)")
        #expect(try fixture.snapshot() == before)
    }

    @Test(
        "content with a separate field gives INVALID_AGENT, and changes no file",
        arguments: ["add agent", "edit agent"], ["name", "description", "model", "color", "body"])
    func contentWithAFieldIsRefused(op: String, field: String) async throws {
        let fixture = try await WriteFixture.make(user: op == "add agent" ? [:] : Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call(op, ["id": Self.id, "content": Self.noDescriptionText, field: Self.id])

        #expect(answer == AgentWriterError.contentWithFields.toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test(
        "edit agent with path and no content gives INVALID_AGENT, and changes no file",
        arguments: [[:], ["description": newDescription]] as [[String: String]])
    func pathWithNoContentIsRefused(fields: [String: String]) async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call(
            "edit agent", ["id": Self.id, "path": Self.notesDocument].merging(fields) { given, _ in given })

        #expect(answer == AgentWriterError.pathWithoutContent.toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test("edit agent with a path out of the folder is refused, and changes no file")
    func pathOutOfTheFolderIsRefused() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()
        let path = "../\(Self.notesDocument)"

        let answer = try await fixture.call("edit agent", ["id": Self.id, "path": path, "content": Self.notesText])

        #expect(answer == AgentWriterError.unsafeDocument(path).toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test("add agent with no content and no description gives INVALID_AGENT, and writes no file")
    func addWithNoDescriptionIsRefused() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call("add agent", ["id": Self.id, "body": Self.newBody])

        #expect(answer == AgentWriterError.missingDescription.toolAnswer)
        #expect(try fixture.snapshot() == before)
    }

    @Test("edit agent with no content and no field changes no file, and says so")
    func editWithNothingChangesNoFile() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call("edit agent", ["id": Self.id])

        #expect(answer == AgentsToolWriteText.nothingToEdit(Self.id))
        #expect(try fixture.snapshot() == before)
    }

    // MARK: - remove agent

    @Test("remove agent moves the agent folder away, and the catalog does not hold the agent")
    func removeDeletesTheAgent() async throws {
        let fixture = try await WriteFixture.make(user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }

        _ = try await fixture.call("remove agent", ["name": Self.id])

        #expect(!FileManager.default.fileExists(atPath: fixture.user.root.appendingPathComponent(Self.id).path))
        #expect(fixture.registry.catalog().definition(named: Self.id) == nil)
    }

    @Test("the answer of remove agent names the layer and the Trash")
    func removeAnswerNamesTheLayerAndTheTrash() async throws {
        let fixture = try await WriteFixture.make(user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }

        let answer = try await fixture.call("remove agent", ["name": Self.id])

        #expect(answer.hasPrefix("Moved the agent `\(Self.id)` from the user layer to the Trash"), "\(answer)")
    }

    @Test("remove agent with the layer project moves the project folder, keeps the user copy, and names the project layer")
    func removeOfTheProjectLayerDeletesOnlyTheProjectCopy() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles, project: Self.agentFiles)
        defer { fixture.delete() }
        let folder = fixture.project.root.appendingPathComponent(Self.id, isDirectory: true).path

        let answer = try await fixture.call("remove agent", ["name": Self.id, "layer": Self.projectLayer])

        #expect(!FileManager.default.fileExists(atPath: folder))
        #expect(try fixture.user.text(at: AgentFolderFixture.documentPath(of: Self.id)) == Self.agentText)
        #expect(answer.hasPrefix("Moved the agent `\(Self.id)` from the project layer to the Trash"), "\(answer)")
    }

    @Test("remove agent with the layer project leaves the user copy in the catalog")
    func removeOfTheProjectLayerLeavesTheUserCopyInTheCatalog() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles, project: Self.agentFiles)
        defer { fixture.delete() }

        _ = try await fixture.call("remove agent", ["name": Self.id, "layer": Self.projectLayer])

        #expect(fixture.registry.catalog().definition(named: Self.id)?.layer.source == .user)
    }

    // MARK: - The layer

    @Test(
        "add agent takes each layer value in lower case and upper case, and everywhere is the user layer",
        arguments: [
            ("user", "user"), ("USER", "user"), ("everywhere", "user"), ("EVERYWHERE", "user"),
            ("project", "project"), ("PROJECT", "project")
        ])
    func eachLayerValueNamesItsLayer(value: String, layer: String) async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        let added = try await fixture.call("add agent", ["id": Self.id, "content": Self.agentText, "layer": value])
        let edited = try await fixture.call("edit agent", ["id": Self.id, "content": Self.agentText, "layer": value])
        let removed = try await fixture.call("remove agent", ["id": Self.id, "layer": value])

        #expect(added.hasPrefix("Added the agent `\(Self.id)` to the \(layer) layer"), "\(added)")
        #expect(edited.hasPrefix("Edited the agent `\(Self.id)` in the \(layer) layer"), "\(edited)")
        #expect(removed.hasPrefix("Moved the agent `\(Self.id)` from the \(layer) layer to the Trash"), "\(removed)")
    }

    @Test(
        "edit agent with no layer changes the project copy, also when the user layer holds a copy",
        arguments: [[:], agentFiles])
    func editWithNoLayerChangesTheProjectCopy(user: [String: String]) async throws {
        let fixture = try await WriteFixture.make(user: user, project: Self.agentFiles)
        defer { fixture.delete() }
        let path = AgentFolderFixture.documentPath(of: Self.id)

        let answer = try await fixture.call("edit agent", ["id": Self.id, "content": Self.editedText])

        #expect(answer.hasPrefix("Edited the agent `\(Self.id)` in the project layer"), "\(answer)")
        #expect(try fixture.project.text(at: path) == Self.editedText)
        if !user.isEmpty {
            #expect(try fixture.user.text(at: path) == Self.agentText)
        }
    }

    @Test(
        "remove agent with no layer moves the project copy to the Trash, and a user copy stays",
        arguments: [[:], agentFiles])
    func removeWithNoLayerDeletesTheProjectCopy(user: [String: String]) async throws {
        let fixture = try await WriteFixture.make(user: user, project: Self.agentFiles)
        defer { fixture.delete() }

        let remaining: DotfolderStack.Source? = user.isEmpty ? nil : .user

        let answer = try await fixture.call("remove agent", ["id": Self.id])

        #expect(answer.hasPrefix("Moved the agent `\(Self.id)` from the project layer to the Trash"), "\(answer)")
        #expect(fixture.registry.catalog().definition(named: Self.id)?.layer.source == remaining)
    }

    @Test(
        "edit agent and remove agent with no layer of an agent that only a read-only layer holds change no file",
        arguments: ["edit agent", "remove agent"])
    func aChangeOfAReadOnlyAgentGivesTheCorrective(op: String) async throws {
        let defaults = try TemporaryLayer.make(holding: Self.agentFiles)
        defer { try? defaults.delete() }
        let user = try TemporaryLayer.makeEmpty()
        defer { try? user.delete() }
        let harness = try await AgentsToolHarness.make(
            registry: AgentRegistry(layers: [defaults.layer(source: .defaults), user.userLayer], watch: false))
        defer { try? harness.delete() }
        let before = try TemporaryLayer.snapshot(of: [defaults, user])

        let answer = try await harness.call(op, ["id": Self.id, "content": Self.editedText])

        let message =
            op == "remove agent"
            ? AgentWriterError.readOnlyTrash(Self.id).toolAnswer : AgentWriterError.readOnly(Self.id).toolAnswer
        #expect(answer == Self.answer(of: op, message))
        #expect(try TemporaryLayer.snapshot(of: [defaults, user]) == before)
    }

    // MARK: - Correctives

    /// The answer of a write call that sends `content`: `remove agent` has no parameter `content`, thus its answer
    /// names the key that it ignored.
    ///
    /// - Parameters:
    ///   - op: The op of the call.
    ///   - message: The text of the answer with no ignored key.
    /// - Returns: The whole answer.
    private static func answer(of op: String, _ message: String) -> String {
        op == "remove agent" ? IgnoredKeys.text(message, ignoring: ["content"], has: ["id", "layer"]) : message
    }

    @Test("a layer that is not user or project gives a corrective that names the two layers, and changes no file")
    func aBadLayerGivesACorrective() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call(
            "add agent", ["id": Self.id, "content": Self.agentText, "layer": Self.badLayer])

        #expect(answer == Self.badLayerText)
        #expect(try fixture.snapshot() == before)
    }

    @Test("the corrective of a reserved id names each reserved id")
    func reservedIDCorrectiveNamesTheReservedIDs() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.call("add agent", ["id": "skills", "content": Self.agentText])

        for id in ["agents", "partials", "profiles", "rules", "skills"] {
            #expect(answer.contains("'\(id)'"))
        }
    }

    @Test(
        "the corrective of the reserved id schedules says that it is the folder of the schedules of the layer",
        arguments: ["add agent", "edit agent"])
    func schedulesCorrectiveSaysWhy(op: String) async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }

        let answer = try await fixture.call(op, ["id": "schedules", "content": Self.agentText])

        #expect(answer.contains("'schedules/' is the folder of the schedules of the layer"))
    }

    @Test(
        "a bad id, a reserved id and a missing agent give the corrective of the writer, and change no file",
        arguments: [
            ("add agent", "Bad_ID", AgentWriterError.invalidID("Bad_ID")),
            ("add agent", "skills", AgentWriterError.reservedID("skills")),
            ("add agent", "profiles", AgentWriterError.reservedID("profiles")),
            ("remove agent", "reviewer", AgentWriterError.notFound(id: "reviewer", layer: .user, existsIn: [])),
            ("edit agent", "reviewer", AgentWriterError.notFound(id: "reviewer", layer: .user, existsIn: []))
        ])
    func aRefusedWriteGivesTheCorrectiveOfTheWriter(op: String, name: String, error: AgentWriterError) async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let before = try fixture.snapshot()

        let answer = try await fixture.call(op, ["id": name, "content": Self.agentText])

        #expect(answer == Self.answer(of: op, error.toolAnswer))
        #expect(try fixture.snapshot() == before)
    }

    @Test(
        "edit agent and remove agent with the layer project of an agent that only the user layer holds give the corrective of the writer, and change no file",
        arguments: ["edit agent", "remove agent"])
    func aProjectLayerWriteOfAUserOnlyAgentGivesTheCorrective(op: String) async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles)
        defer { fixture.delete() }
        let before = try fixture.snapshot()
        let error = AgentWriterError.notFound(id: Self.id, layer: .project, existsIn: [.user])

        let answer = try await fixture.call(
            op, ["id": Self.id, "content": Self.agentText, "layer": Self.projectLayer])

        #expect(answer == Self.answer(of: op, error.toolAnswer))
        #expect(try fixture.snapshot() == before)
    }

    // MARK: - Change events

    @Test("add agent gives one change event with the id in added")
    func addGivesOneEvent() async throws {
        let fixture = try await WriteFixture.make()
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        _ = try await fixture.call("add agent", ["id": Self.id, "content": Self.agentText])
        let event = try await fixture.firstEvent(after: start)

        #expect(event.ids == ChangedIDs(added: [Self.id]))
        #expect(try await fixture.cursor() == event.cursor)
    }

    @Test("remove agent gives one change event with the id in removed")
    func removeGivesOneEvent() async throws {
        let fixture = try await WriteFixture.make(user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        _ = try await fixture.call("remove agent", ["name": Self.id])
        let event = try await fixture.firstEvent(after: start)

        #expect(event.ids == ChangedIDs(removed: [Self.id]))
        #expect(try await fixture.cursor() == event.cursor)
    }

    @Test("edit agent of the winning AGENT.md gives one change event with the id in changed")
    func editOfTheAgentDocumentGivesOneEvent() async throws {
        let fixture = try await WriteFixture.make(user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        _ = try await fixture.call("edit agent", ["id": Self.id, "content": Self.editedText])
        let event = try await fixture.firstEvent(after: start)

        #expect(event.ids == ChangedIDs(changed: [Self.id]))
        #expect(try await fixture.cursor() == event.cursor)
    }

    @Test("edit agent with the layer project of the winning AGENT.md gives one change event with the id in changed")
    func editOfTheProjectAgentDocumentGivesOneEvent() async throws {
        let fixture = try await WriteFixture.make(user: Self.agentFiles, project: Self.agentFiles)
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        _ = try await fixture.call(
            "edit agent", ["id": Self.id, "content": Self.editedText, "layer": Self.projectLayer])
        let event = try await fixture.firstEvent(after: start)

        #expect(event.ids == ChangedIDs(changed: [Self.id]))
        #expect(try await fixture.cursor() == event.cursor)
    }

    @Test("edit agent of a resource document gives no change event")
    func editOfAResourceDocumentGivesNoEvent() async throws {
        let fixture = try await WriteFixture.make(user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        _ = try await fixture.call(
            "edit agent", ["id": Self.id, "path": Self.notesDocument, "content": Self.notesText])

        #expect(try await fixture.cursor() == start)
    }

    @Test("edit agent of a copy that a higher layer hides gives no change event")
    func editOfAHiddenCopyGivesNoEvent() async throws {
        let fixture = try await WriteFixture.make(
            user: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText],
            project: [AgentFolderFixture.documentPath(of: Self.id): Self.agentText])
        defer { fixture.delete() }
        let start = try await fixture.cursor()

        _ = try await fixture.call(
            "edit agent", ["id": Self.id, "content": Self.editedText, "layer": Self.userLayer])

        #expect(try await fixture.cursor() == start)
    }

    // MARK: - Verb aliases

    @Test("each verb alias of a write operation runs that operation", arguments: verbAliases)
    func verbAliasRunsTheOperation(_ alias: (op: String, action: String)) async throws {
        let existing = alias.action == "Added" ? [:] : [AgentFolderFixture.documentPath(of: Self.id): Self.agentText]
        let fixture = try await WriteFixture.make(user: existing)
        defer { fixture.delete() }

        let answer = try await fixture.call(alias.op, ["id": Self.id, "content": Self.agentText])

        #expect(answer.hasPrefix("\(alias.action) the agent `\(Self.id)`"))
    }
}

/// An `agents` tool over a `user < project` stack in temporary folders, with
/// the calls that the write tests make.
struct WriteFixture {
    /// The user layer.
    let user: TemporaryLayer

    /// The project layer.
    let project: TemporaryLayer

    /// The tool and its runner.
    let harness: AgentsToolHarness

    /// The registry of the runner. It does not watch its layers.
    var registry: AgentRegistry {
        harness.runHarness.registry
    }

    /// Makes the two layers with the files that a test gives, and a tool
    /// over a loaded registry of the two layers.
    ///
    /// - Parameters:
    ///   - user: The files of the user layer, by path.
    ///   - project: The files of the project layer, by path.
    ///   - script: The script of the runs that the test starts. The default
    ///     is an empty script.
    /// - Returns: The fixture. The test deletes it.
    /// - Throws: The error of the file system, or of the harness.
    static func make(
        user: [String: String] = [:], project: [String: String] = [:],
        script: ScriptedAgentScript = ScriptedAgentScript([])
    ) async throws -> WriteFixture {
        let userLayer = try TemporaryLayer.make(holding: user)
        let projectLayer = try TemporaryLayer.make(holding: project)
        let registry = AgentRegistry(layers: [userLayer.userLayer, projectLayer.layer], watch: false)
        do {
            let harness = try await AgentsToolHarness.make(script: script, registry: registry)
            return WriteFixture(user: userLayer, project: projectLayer, harness: harness)
        } catch {
            try? userLayer.delete()
            try? projectLayer.delete()
            throw error
        }
    }

    /// Calls the tool with the op `operation` and the fields `fields`.
    ///
    /// - Parameters:
    ///   - operation: The `op` of the payload.
    ///   - fields: The other fields of the payload.
    /// - Returns: The answer of the tool.
    /// - Throws: The error of the tool.
    func call(_ operation: String, _ fields: [String: String]) async throws -> String {
        try await harness.call(operation, fields)
    }

    /// Reads each item of the two layers.
    ///
    /// - Returns: The contents of each item, by its path.
    /// - Throws: The error of the file system.
    func snapshot() throws -> [String: Data] {
        try TemporaryLayer.snapshot(of: [user, project])
    }

    /// Queries the root `cursor` of the `agents` endpoint of the registry.
    ///
    /// - Returns: The cursor of the newest change.
    /// - Throws: The fault of the endpoint.
    func cursor() async throws -> String {
        try await ChangeEvent.cursor(of: try registry.agentsGraph())
    }

    /// Gives the first change event after a cursor.
    ///
    /// The read first checks that the cursor moved. Thus a call that
    /// appended no event fails the test at once, and the subscription does
    /// not wait for an event that never comes (test rule T1).
    ///
    /// - Parameter start: The cursor to resume after.
    /// - Returns: The event.
    /// - Throws: The fault of the endpoint, or a failed requirement when no
    ///   event follows `start`.
    func firstEvent(after start: String) async throws -> ChangeEvent {
        try #require(try await cursor() != start, "no change event after \(start)")
        return try await ChangeEvent.first(after: start, of: try registry.agentsGraph())
    }

    /// Removes the folders of the fixture.
    func delete() {
        try? harness.delete()
        try? user.delete()
        try? project.delete()
    }
}
