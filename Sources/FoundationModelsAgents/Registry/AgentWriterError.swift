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
