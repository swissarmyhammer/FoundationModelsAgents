import Foundation
import FoundationModelsExtras
import Marketplace

/// The reason why `AgentWriter` refused or could not do a write.
///
/// Each case is one two-part error (Extras `docs/SHARED-SURFACES.md`, "The
/// two-part error"): a ``code``, a ``message`` for a person and a
/// ``correction`` for a model. The `agents` tool answers its `toolAnswer`,
/// and the `agents` endpoint gives the same value as a GraphQL error.
enum AgentWriterError: CoordinatedWriteError, CodedError, Equatable {
    /// The id is not a valid agent id (`AgentDefinitionRules.isValidID`).
    case invalidID(String)

    /// The id is reserved (`AgentWriter.reservedIDs`): the name of a folder
    /// of the layer layout or of a settings folder, for example `agents`,
    /// `skills` or `profiles`.
    case reservedID(String)

    /// The agent exists in the target layer, thus an add cannot write it.
    case alreadyExists(id: String, layer: AgentWriteLayer)

    /// The agent does not exist in the target layer. `existsIn` holds the
    /// source of each local layer where the agent exists, lowest first.
    case notFound(id: String, layer: AgentWriteLayer, existsIn: [DotfolderStack.Source])

    /// Only read-only layers hold the agent: the defaults layer or a
    /// marketplace.
    case readOnly(String)

    /// A trash of an agent that only read-only layers hold. Only a writable
    /// layer has a Trash.
    case readOnlyTrash(String)

    /// The `layer` value of a call names no write layer.
    case invalidLayer(String)

    /// The document path is empty, absolute, has a `..` component, goes out
    /// of the agent folder, or goes into the folder of a different item.
    case unsafeDocument(String)

    /// The call gives the full text of a file and also a separate field.
    case contentWithFields

    /// The call gives the path of a file and not its full text.
    case pathWithoutContent

    /// The call makes an agent, and gives no full text and no description.
    case missingDescription

    /// The frontmatter of the `AGENT.md` of the agent is not a YAML mapping,
    /// thus a key of it cannot change. A file with no frontmatter is not this
    /// error: the line edit adds the fences.
    case unreadableFrontmatter(String)

    /// The line edit of the frontmatter of the `AGENT.md` refused the change
    /// (`FrontmatterLineEdit`), thus no key changes. `reason` tells what a
    /// person must correct in the file (`FrontmatterEditRefusal`).
    case uneditableFrontmatter(id: String, reason: String)

    /// The change gives the `AGENT.md` new findings of the severity `warning`
    /// or `skip`. `findings` holds the text of each one.
    case invalidFile(id: String, findings: [String])

    /// The tag change is refused by `CatalogTags.edit(add:remove:)`: an
    /// empty tag, or a tag in both lists. Its code is `INVALID_TAGS`.
    case invalidTags(TagEditError)

    /// The call gives the full text of `AGENT.md` in `content` and also a tag
    /// change (rule y of the tags design).
    case contentWithTags

    /// An untag of a tag that the read-only file of the agent has (rule c of
    /// the tags design). Nothing changes, also when the facts entry has the
    /// tag.
    case readOnlyFileTag(id: String, tag: String)

    /// An untag of a tag that only the nested `metadata.tags` of the file
    /// has. The line edit cannot change a nested key (rule d2). The value is
    /// the path of the file.
    case nestedTag(file: String)

    /// A tag change of an agent that only read-only layers hold, in a
    /// registry with no user layer: there is no facts file.
    case noFactsFile(String)

    /// The facts file cannot take the edit by lines. Its code is
    /// `UNEDITABLE_FILE`.
    case uneditableFactsFile(file: String, reason: String)

    /// The write of the `AGENT.md` or of the facts file failed. The value is
    /// the message of the shared write (`TagWriteError`). Its code is
    /// `FILE_FAILED`.
    case fileFailed(String)

    /// The agent `default` has the layer root as its folder, thus a remove
    /// cannot delete it.
    case cannotRemoveDefault

    /// The stack has no local layer of this source.
    case layerUnavailable(AgentWriteLayer)

    /// No agent copy in the Trash has these ids or trash ids.
    case notInTrash(ids: [String])

    /// A live agent with the id is in the layer that a restore writes to, thus
    /// the restore changed nothing.
    case restoreBlocked(id: String, layer: AgentWriteLayer)

    /// An `empty trash` gave an empty list of ids.
    case noTrashIDs

    /// The file coordinator could not coordinate the access. The value is the
    /// description of its error.
    case coordinationFailed(String)

    /// The file system refused the write or the delete. The value is the
    /// description of its error.
    case writeFailed(String)

    /// Why an id is reserved, for each reserved id with a reason of its own.
    private static let reservedReasons = [
        ScheduleLayerScan.directoryName:
            "'\(ScheduleLayerScan.directoryName)/' is the folder of the schedules of the layer, "
            + "with one '\(ScheduleLayerScan.documentPath(of: "<id>"))' for each schedule"
    ]

    /// Why each other reserved id is reserved.
    private static let layoutReason = "it is the name of a folder of the layer layout or of a settings folder"

    /// The group of the fields that a correction names.
    private static let group = GroupCorrection.agents

    /// The text between two items of a list.
    private static let listSeparator = ", "

    /// The error of a refused trash: a read-only agent cannot go to the
    /// Trash (``readOnlyTrash(_:)``). Each other error stays.
    var trashRefusal: AgentWriterError {
        guard case .readOnly(let id) = self else {
            return self
        }
        return .readOnlyTrash(id)
    }

    /// Gives why `id` is reserved.
    ///
    /// - Parameter id: A reserved id.
    /// - Returns: The reason, for the correction of ``reservedID(_:)``.
    private static func reservedReason(of id: String) -> String {
        reservedReasons[id] ?? layoutReason
    }

    /// The code of the error, the same code that the `agents` endpoint gives:
    /// `AGENT_EXISTS`, `AGENT_READ_ONLY`, `NOT_FOUND`, `INTERNAL` for a
    /// failed file access, the shared codes of the tags design
    /// (`CatalogTags.Code`), and `INVALID_AGENT` for each other error.
    var code: String {
        switch self {
        case .alreadyExists, .restoreBlocked:
            AgentsAliases.agent.errorCodes.exists
        case .readOnly, .readOnlyTrash, .noFactsFile:
            AgentsAliases.agent.errorCodes.readOnly
        case .notFound, .notInTrash:
            ToolkitCode.notFound
        case .coordinationFailed, .writeFailed:
            ToolkitCode.internalFailure
        case .uneditableFrontmatter, .uneditableFactsFile:
            CatalogTags.Code.uneditableFile
        case .invalidTags:
            CatalogTags.Code.invalidTags
        case .fileFailed:
            CatalogTags.Code.fileFailed
        case .invalidID, .reservedID, .invalidLayer, .unsafeDocument, .contentWithFields, .pathWithoutContent,
            .missingDescription, .unreadableFrontmatter, .invalidFile, .contentWithTags, .readOnlyFileTag, .nestedTag,
            .cannotRemoveDefault, .layerUnavailable, .noTrashIDs:
            AgentsAliases.agent.errorCodes.invalid
        }
    }

    /// The text for a person, in Apple's style: what is wrong. It names no
    /// operation, tool, field or argument.
    var message: String {
        texts.message
    }

    /// The text for a model: what is wrong, and what to do next. It names
    /// the field of the group `agents`.
    var correction: String? {
        texts.correction
    }

    /// The two texts of the error.
    private var texts: TwoPartText {
        switch self {
        case .invalidID, .reservedID, .invalidLayer, .layerUnavailable, .unsafeDocument:
            inputTexts
        case .alreadyExists, .notFound, .readOnly, .readOnlyTrash, .cannotRemoveDefault:
            placeTexts
        case .contentWithFields, .pathWithoutContent, .missingDescription, .unreadableFrontmatter,
            .uneditableFrontmatter, .invalidFile:
            fileTexts
        case .invalidTags, .contentWithTags, .readOnlyFileTag, .nestedTag, .noFactsFile, .uneditableFactsFile,
            .fileFailed:
            tagTexts
        case .notInTrash, .restoreBlocked, .noTrashIDs, .coordinationFailed, .writeFailed:
            trashAndAccessTexts
        }
    }

    /// The texts of an id, a layer or a path that a write cannot take.
    private var inputTexts: TwoPartText {
        switch self {
        case .invalidID(let id):
            TwoPartText(
                message: "“\(id)” can’t be used as the ID of an agent.",
                correction: "The id '\(id)' is not valid. An agent id has 1 to \(AgentDefinition.idCharacterLimit) "
                    + "characters of a-z, 0-9 and '-'. It does not start or end with '-', and it does not contain "
                    + "'--'. Use a different id.")
        case .reservedID(let id):
            TwoPartText(
                message: "“\(id)” is reserved, so it can’t be used as the ID of an agent.",
                correction: "The id '\(id)' is reserved: \(Self.reservedReason(of: id)). The reserved ids are "
                    + AgentWriter.reservedIDs.sorted().map { "'\($0)'" }.joined(separator: Self.listSeparator)
                    + ". Use a different id.")
        case .invalidLayer(let name):
            TwoPartText(
                message: "“\(name)” isn’t a layer that can be changed.",
                correction: AgentsToolWriteText.invalidLayer(name))
        case .layerUnavailable(let layer):
            TwoPartText(
                message: "The \(layer.rawValue) layer isn’t available here.",
                correction: "The '\(layer.rawValue)' layer is not available here. Use a different layer.")
        default:
            documentTexts
        }
    }

    /// The texts of a document path that is not safe.
    private var documentTexts: TwoPartText {
        let document = if case .unsafeDocument(let document) = self { document } else { "" }
        return TwoPartText(
            message: "“\(document)” isn’t a file that an agent can have.",
            correction: "The document path '\(document)' is not safe. Use a relative path in the agent folder with no "
                + "'..' component, for example '\(MarketplaceLayer.agentDocumentName)' or 'notes/plan.md'. A "
                + "document of the agent '\(AgentCatalog.defaultAgentID)' cannot go into the folder of a different "
                + "item.")
    }

    /// The texts of an agent that is, or is not, in a layer.
    private var placeTexts: TwoPartText {
        switch self {
        case .alreadyExists(let id, let layer):
            TwoPartText(
                message: "The agent “\(id)” already exists in the \(layer.rawValue) layer.",
                correction: "The agent '\(id)' exists in the '\(layer.rawValue)' layer. To change it, "
                    + GroupCorrection.use("update(input: {id: \(GroupCorrection.quoted(id))})", in: Self.group))
        case .notFound(let id, let layer, let existsIn):
            TwoPartText(
                message: "The agent “\(id)” isn’t in the \(layer.rawValue) layer.",
                correction: Self.notFoundCorrection(id: id, layer: layer, existsIn: existsIn))
        case .readOnly(let id):
            TwoPartText(
                message: "“\(id)” is read-only, so it can’t be changed.",
                correction: "The agent '\(id)' is only in a read-only layer, thus you cannot change or remove it "
                    + "there. To override it, " + Self.overrideCall(of: id, in: .user)
                    + " The layer \(AgentWriteLayer.project.catalogName.rawValue) is also writable.")
        case .readOnlyTrash(let id):
            TwoPartText(
                message: "“\(id)” is read-only, so it can’t be moved to the Trash.",
                correction: Trash.readOnlyCorrective(id: id, noun: AgentsAliases.agent.singular))
        default:
            TwoPartText(
                message: "The default agent can’t be removed.",
                correction: "You cannot remove the agent '\(AgentCatalog.defaultAgentID)', because its folder is the "
                    + "layer root. To change its \(MarketplaceLayer.agentDocumentName), "
                    + GroupCorrection.use(
                        "update(input: {id: \(GroupCorrection.quoted(AgentCatalog.defaultAgentID))})", in: Self.group))
        }
    }

    /// Gives the sentence of the add that overrides an agent in a layer.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - layer: The layer of the new copy.
    /// - Returns: The sentence.
    private static func overrideCall(of id: String, in layer: AgentWriteLayer) -> String {
        GroupCorrection.use(
            "add(input: {id: \(GroupCorrection.quoted(id)), layer: \(layer.catalogName.rawValue)})", in: group)
    }

    /// The texts of a call or a file that the write cannot take.
    private var fileTexts: TwoPartText {
        switch self {
        case .contentWithFields:
            TwoPartText(
                message: "The full text of a file can’t be changed together with its separate settings.",
                correction: "'content' is the full text of the file, thus it cannot go together with a separate "
                    + "field, for example 'name' or 'body'. Give 'content' or the separate fields, not the two.")
        case .pathWithoutContent:
            TwoPartText(
                message: "A file was named without its new text.",
                correction: "'path' names the file that 'content' replaces. Give 'content' with it, or leave 'path' "
                    + "out.")
        case .missingDescription:
            TwoPartText(
                message: "A new agent needs a description.",
                correction: "A new agent must have a 'description', or 'content' with the full text of its "
                    + "\(MarketplaceLayer.agentDocumentName).")
        case .unreadableFrontmatter(let id), .uneditableFrontmatter(let id, _):
            TwoPartText(
                message: "The settings at the top of the file of “\(id)” can’t be changed, so nothing changed.",
                correction: frontmatterCorrection(of: id))
        default:
            invalidFileTexts
        }
    }

    /// Gives the correction of a frontmatter that cannot change: why, and
    /// the change of the full text that corrects the file.
    ///
    /// - Parameter id: The id of the agent.
    /// - Returns: The correction.
    private func frontmatterCorrection(of id: String) -> String {
        let fix = " To correct the file, "
            + GroupCorrection.use("update(input: {id: \(GroupCorrection.quoted(id)), content: ...})", in: Self.group)
        guard case .uneditableFrontmatter(_, let reason) = self else {
            return "The frontmatter of the AGENT.md of '\(id)' is not a YAML mapping, thus a key cannot change." + fix
        }
        return "The frontmatter of the AGENT.md of '\(id)' cannot change line by line, thus no file changed: "
            + reason + fix
    }

    /// The texts of a new file with findings.
    private var invalidFileTexts: TwoPartText {
        let (id, findings) = if case .invalidFile(let id, let findings) = self { (id, findings) } else { ("", []) }
        let list = findings.joined(separator: "; ")
        return TwoPartText(
            message: "The agent “\(id)” isn’t valid: \(list).",
            correction: "The agent '\(id)' is not valid: \(list). No file changed. Correct the values that the "
                + "findings name, then send the call again.")
    }

    /// The texts of a tag change.
    private var tagTexts: TwoPartText {
        switch self {
        case .invalidTags(let error):
            TwoPartText(message: Self.tagMessage(of: error), correction: error.message)
        case .contentWithTags:
            TwoPartText(
                message: "Tags can’t be changed together with the full text of a file.",
                correction: "The new content holds the key tags; give the tags there, or change them in a call of "
                    + "their own.")
        case .readOnlyFileTag(let id, let tag):
            TwoPartText(
                message: "The tag “\(tag)” is part of the read-only file of “\(id)”, so it can’t be removed.",
                correction: "The tag \(tag) is in the read-only file of \(id); it cannot be removed. Copy the item "
                    + "to a writable layer to change its file: " + Self.overrideCall(of: id, in: .user))
        case .nestedTag(let file):
            TwoPartText(
                message: "The tags of \(file) are nested, so they can’t be changed here.",
                correction: "Move the tags of \(file) to the top-level key tags.")
        case .noFactsFile:
            TwoPartText(
                message: "Tags can’t be added to a read-only agent here.",
                correction: "This host gives no facts file, so a read-only agent cannot take tags.")
        default:
            factsFileTexts
        }
    }

    /// The texts of a facts file that cannot take the edit, and of a failed
    /// shared write.
    private var factsFileTexts: TwoPartText {
        guard case .uneditableFactsFile(let file, let reason) = self else {
            let reason = if case .fileFailed(let reason) = self { reason } else { "" }
            return TwoPartText(message: "The change couldn’t be saved.", correction: reason)
        }
        return TwoPartText(
            message: "The file \(file) can’t be changed line by line, so nothing changed.",
            correction: "The facts file \(file) cannot change line by line, thus no file changed: \(reason)")
    }

    /// Gives the person text of a tag change that the shared edit refuses.
    ///
    /// - Parameter error: The refusal of `CatalogTags.edit(add:remove:)`.
    /// - Returns: The text.
    static func tagMessage(of error: TagEditError) -> String {
        switch error {
        case .inBothLists(let tag): "The tag “\(tag)” can’t be both added and removed."
        case .empty: "A tag can’t be empty."
        }
    }

    /// The texts of the Trash and of a failed file access.
    private var trashAndAccessTexts: TwoPartText {
        switch self {
        case .notInTrash(let ids):
            TwoPartText(
                message: Self.notInTrashMessage(ids: ids, noun: AgentsAliases.agent),
                correction: "No agent with the id or the trash id "
                    + ids.map { "'\($0)'" }.joined(separator: Self.listSeparator) + " is in the Trash. "
                    + Trash.searchCorrective(group: Self.group))
        case .restoreBlocked(let id, let layer):
            TwoPartText(
                message: "The agent “\(id)” is already in the \(layer.rawValue) layer, so nothing was restored.",
                correction: "The agent '\(id)' is already in the '\(layer.rawValue)' layer, thus the restore changed "
                    + "nothing. Move that agent to the Trash first, or give it another id, and then restore again. "
                    + "To move it, " + GroupCorrection.use("trash(input: {id: \(GroupCorrection.quoted(id))})", in: Self.group))
        case .noTrashIDs:
            TwoPartText(
                message: "No agents were chosen, so nothing was deleted.",
                correction: "The list of ids is empty, thus nothing was deleted. Give one id or more, or leave the ids "
                    + "out to delete each agent in the Trash.")
        default:
            accessTexts
        }
    }

    /// Gives the person text of ids that select no copy in the Trash.
    ///
    /// - Parameters:
    ///   - ids: The ids.
    ///   - noun: The noun of the items.
    /// - Returns: The text.
    static func notInTrashMessage(ids: [String], noun: NounAliasTable) -> String {
        let names = ids.map { "“\($0)”" }.joined(separator: listSeparator)
        let items = ids.count == 1 ? "the \(noun.singular) \(names)" : "the \(noun.plural) \(names)"
        return "The Trash doesn’t have \(items)."
    }

    /// The texts of a failed coordination or write of a file.
    private var accessTexts: TwoPartText {
        guard case .writeFailed(let reason) = self else {
            let reason = if case .coordinationFailed(let reason) = self { reason } else { "" }
            return Self.coordinationTexts(reason: reason)
        }
        return Self.writeTexts(reason: reason)
    }

    /// Gives the texts of a failed coordination of a file. The writer of the
    /// schedules gives the same texts.
    ///
    /// - Parameter reason: The description of the error of the coordinator.
    /// - Returns: The texts.
    static func coordinationTexts(reason: String) -> TwoPartText {
        TwoPartText(
            message: "The file couldn’t be opened. Try again.",
            correction: "The coordinated access to the file failed: \(reason). Try again.")
    }

    /// Gives the texts of a failed write of a file. The writer of the
    /// schedules gives the same texts.
    ///
    /// - Parameter reason: The description of the error of the file system.
    /// - Returns: The texts.
    static func writeTexts(reason: String) -> TwoPartText {
        TwoPartText(
            message: "The change couldn’t be saved.",
            correction: "The change to the file failed: \(reason). Make sure that the folder is writable, then try "
                + "again.")
    }

    /// Gives the correction of `notFound`.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - layer: The target layer.
    ///   - existsIn: The source of each local layer where the agent exists.
    /// - Returns: The text. It names each layer where the agent exists, thus
    ///   the model can select the correct layer or add an override.
    private static func notFoundCorrection(
        id: String, layer: AgentWriteLayer, existsIn: [DotfolderStack.Source]
    ) -> String {
        let missing = "The agent '\(id)' does not exist in the '\(layer.rawValue)' layer."
        guard !existsIn.isEmpty else {
            return missing + " To see the agents, or to make it, "
                + GroupCorrection.use("list, or add(input: {id: \(GroupCorrection.quoted(id))})", in: group)
        }
        let layers = existsIn.map { "'\($0)'" }.joined(separator: listSeparator)
        let writable = AgentWriteLayer.names(quotedWith: "'")
        return missing + " It exists in these layers: \(layers). To change a copy in the \(writable) layer, use that "
            + "layer. To override a copy, " + overrideCall(of: id, in: layer)
    }
}
