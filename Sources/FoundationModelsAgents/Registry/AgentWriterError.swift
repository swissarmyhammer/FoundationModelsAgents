import Foundation
import FoundationModelsExtras
import Marketplace

/// The reason why `AgentWriter` refused or could not do a write.
///
/// Each case has a corrective ``message``. The `agents` tool gives the
/// message to the model, thus the message tells the model what to do next.
enum AgentWriterError: CoordinatedWriteError, Equatable {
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

    /// The advice that tells how to see the Trash.
    static let listTrashAdvice = "Use 'list agents' with the filter 'is:\(Trash.metadataKey)' to see the Trash."

    /// Why each other reserved id is reserved.
    private static let layoutReason = "it is the name of a folder of the layer layout or of a settings folder"

    /// Gives why `id` is reserved.
    ///
    /// - Parameter id: A reserved id.
    /// - Returns: The reason, for the message of ``reservedID(_:)``.
    private static func reservedReason(of id: String) -> String {
        reservedReasons[id] ?? layoutReason
    }

    /// The text for the model: what is wrong, and what to do.
    var message: String {
        switch self {
        case .invalidID(let id):
            "The id '\(id)' is not valid. An agent id has 1 to \(AgentDefinition.idCharacterLimit) characters "
                + "of a-z, 0-9 and '-'. It does not start or end with '-', and it does not contain '--'. "
                + "Use a different id."
        case .reservedID(let id):
            "The id '\(id)' is reserved: \(Self.reservedReason(of: id)). "
                + "The reserved ids are \(AgentWriter.reservedIDs.sorted().map { "'\($0)'" }.joined(separator: ", ")). "
                + "Use a different id."
        case .alreadyExists(let id, let layer):
            "The agent '\(id)' exists in the '\(layer.rawValue)' layer. Use 'edit agent' to change it."
        case .notFound(let id, let layer, let existsIn):
            Self.notFoundMessage(id: id, layer: layer, existsIn: existsIn)
        case .readOnly(let id):
            "The agent '\(id)' is only in a read-only layer, thus you cannot change or remove it there. To "
                + "override it, use 'add agent' with the id '\(id)' and the layer "
                + "\(AgentWriteLayer.names(quotedWith: "'"))."
        case .unsafeDocument(let document):
            "The document path '\(document)' is not safe. Use a relative path in the agent folder with no '..' "
                + "component, for example '\(MarketplaceLayer.agentDocumentName)' or 'notes/plan.md'. A document "
                + "of the agent '\(AgentCatalog.defaultAgentID)' cannot go into the folder of a different item."
        case .contentWithFields:
            "'content' is the full text of the file, thus it cannot go together with a separate field, for example "
                + "'name' or 'body'. Give 'content' or the separate fields, not the two."
        case .pathWithoutContent:
            "'path' names the file that 'content' replaces. Give 'content' with it, or leave 'path' out."
        case .missingDescription:
            "A new agent must have a 'description', or 'content' with the full text of its "
                + "\(MarketplaceLayer.agentDocumentName)."
        case .unreadableFrontmatter(let id):
            "The frontmatter of the AGENT.md of '\(id)' is not a YAML mapping, thus a key cannot change. "
                + "Use 'edit agent' with 'content' to correct the file."
        case .uneditableFrontmatter(let id, let reason):
            "The frontmatter of the AGENT.md of '\(id)' cannot change line by line, thus no file changed: \(reason) "
                + "Use 'edit agent' with 'content' to correct the file."
        case .invalidFile(let id, let findings):
            "The agent '\(id)' is not valid: \(findings.joined(separator: "; "))."
        case .invalidTags(let error):
            error.message
        case .contentWithTags:
            "The new content holds the key tags; give the tags there, or change them in a call of their own."
        case .readOnlyFileTag(let id, let tag):
            "The tag \(tag) is in the read-only file of \(id); it cannot be removed. "
                + "Copy the item to a writable layer to change its file."
        case .nestedTag(let file):
            "Move the tags of \(file) to the top-level key tags."
        case .noFactsFile:
            "This host gives no facts file, so a read-only agent cannot take tags."
        case .uneditableFactsFile(let file, let reason):
            "The facts file \(file) cannot change line by line, thus no file changed: \(reason)"
        case .fileFailed(let message):
            message
        case .cannotRemoveDefault:
            "You cannot remove the agent '\(AgentCatalog.defaultAgentID)', because its folder is the layer root. "
                + "Use 'edit agent' to change its \(MarketplaceLayer.agentDocumentName)."
        case .layerUnavailable(let layer):
            "The '\(layer.rawValue)' layer is not available here. Use a different layer."
        case .notInTrash(let ids):
            "No agent with the id or the trash id \(ids.map { "'\($0)'" }.joined(separator: ", ")) is in the Trash. "
                + Self.listTrashAdvice
        case .restoreBlocked(let id, let layer):
            "The agent '\(id)' is already in the '\(layer.rawValue)' layer, thus the restore changed nothing. Move "
                + "that agent to the Trash first, or give it another id, and then restore again."
        case .noTrashIDs:
            "The list of ids is empty, thus nothing was deleted. Give one id or more, or leave the ids out to "
                + "delete each agent in the Trash."
        case .coordinationFailed(let reason):
            "The coordinated access to the file failed: \(reason). Try again."
        case .writeFailed(let reason):
            "The change to the file failed: \(reason). Make sure that the folder is writable, then try again."
        }
    }

    /// The code that the tool puts before the message, the same code as the
    /// endpoint gives: `INVALID_AGENT` for a call or a file that is not
    /// valid, and the shared codes of the tags design (`CatalogTags.Code`).
    /// `nil` for each other error: the tool then gives the message alone.
    var endpointCode: String? {
        switch self {
        case .contentWithFields, .pathWithoutContent, .missingDescription, .invalidFile, .contentWithTags,
            .readOnlyFileTag, .nestedTag, .noTrashIDs:
            AgentsAliases.agent.errorCodes.invalid
        case .uneditableFrontmatter, .uneditableFactsFile:
            CatalogTags.Code.uneditableFile
        case .invalidTags:
            CatalogTags.Code.invalidTags
        case .fileFailed:
            CatalogTags.Code.fileFailed
        case .invalidID, .reservedID, .alreadyExists, .notFound, .readOnly, .unsafeDocument, .unreadableFrontmatter,
            .noFactsFile, .cannotRemoveDefault, .layerUnavailable, .notInTrash, .restoreBlocked, .coordinationFailed,
            .writeFailed:
            nil
        }
    }

    /// Gives the text of `notFound`.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - layer: The target layer.
    ///   - existsIn: The source of each local layer where the agent exists.
    /// - Returns: The text. It names each layer where the agent exists, thus
    ///   the model can select the correct layer or add an override.
    private static func notFoundMessage(
        id: String, layer: AgentWriteLayer, existsIn: [DotfolderStack.Source]
    ) -> String {
        let missing = "The agent '\(id)' does not exist in the '\(layer.rawValue)' layer."
        guard !existsIn.isEmpty else {
            return missing + " Use 'list agents' to see the agents, or use 'add agent' to make it."
        }
        let layers = existsIn.map { "'\($0)'" }.joined(separator: ", ")
        let writable = AgentWriteLayer.names(quotedWith: "'")
        return missing + " It exists in these layers: \(layers). To change a copy in the \(writable) layer, "
            + "use that layer. To override a copy, use 'add agent' with the layer '\(layer.rawValue)'."
    }
}
