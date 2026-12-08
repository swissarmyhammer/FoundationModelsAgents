import Foundation
import FoundationModelsExtras

/// The answers of the write operations of the `agents` tool: `add agent`,
/// `edit agent`, `enable agent` and `disable agent`, and the operations of the
/// Trash: `trash agent`, `restore agent` and `empty trash`.
///
/// The words of the first sentence of an add, an edit and a remove are the
/// same as the write operations of the `skills` tool (SK-6), with `agent` in
/// place of `skill`.
enum AgentsToolWriteText {
    /// The first sentence of a successful write: what the write did, to
    /// which agent, in which layer, and each file or folder that changed.
    struct Sentence: Sendable {
        /// The sentence of `add agent`.
        static let added = Sentence(action: "Added", preposition: "to")

        /// The sentence of `edit agent`.
        static let edited = Sentence(action: "Edited", preposition: "in")

        /// The sentence of `trash agent`.
        static let trashed = Sentence(action: "Moved", preposition: "from", place: " to the Trash")

        /// The sentence of `restore agent`.
        static let restored = Sentence(action: "Restored", preposition: "to")

        /// The sentence of `enable agent`.
        static let enabled = Sentence(action: "Enabled", preposition: "in")

        /// The sentence of `disable agent`.
        static let disabled = Sentence(action: "Disabled", preposition: "in")

        /// The sentence of `tag agent`.
        static let tagged = Sentence(action: "Tagged", preposition: "in")

        /// The sentence of `untag agent`.
        static let untagged = Sentence(action: "Untagged", preposition: "in")

        /// The first word of the sentence: what the write did.
        let action: String

        /// The word between the agent and the layer.
        let preposition: String

        /// The words after the layer, or none.
        var place = ""

        /// Gives the sentence.
        ///
        /// - Parameters:
        ///   - id: The id of the agent.
        ///   - layer: The layer of the write.
        ///   - changed: Each file or folder that the write changed.
        ///   - noun: The noun of the item. The default is `agent`.
        /// - Returns: For example ``Added the agent `reviewer` to the user layer: `/path/reviewer/AGENT.md`.``
        func text(
            id: String, layer: AgentWriteLayer, changed: [URL], noun: String = AgentsAliases.agent.singular
        ) -> String {
            let paths = changed.map { "`\($0.path)`" }.joined(separator: pathSeparator)
            return "\(action) the \(noun) `\(id)` \(preposition) the \(layer.rawValue) layer\(place): \(paths)."
        }
    }

    /// The text between two paths of one sentence.
    private static let pathSeparator = ", "

    /// The text between two parts of an answer.
    private static let partSeparator = "\n\n"

    /// The answer part of a write that does not change the catalog content
    /// of the agent.
    static let catalogUnchanged = "The catalog did not change."

    /// The answer part of a trash that tells how to restore the agent, and
    /// what deletes it.
    static let trashNext =
        "Use 'restore agent' to put it back. Only 'empty trash' deletes it for good."

    /// Gives the answer part with the trash ids of a trash.
    ///
    /// - Parameter copies: The copies in the Trash.
    /// - Returns: The text.
    static func trashIDs(of copies: [TrashedCopy]) -> String {
        let ids = copies.map { "`\($0.trashID)`" }.joined(separator: pathSeparator)
        return copies.count == 1 ? "The trash id is \(ids)." : "The trash ids are \(ids)."
    }

    /// Gives the answer of `empty trash`.
    ///
    /// - Parameter result: What the empty deleted.
    /// - Returns: The count and each deleted copy, then each id that selects
    ///   no copy.
    static func emptied(_ result: TrashEmptyResult) -> String {
        let noun = result.count == 1 ? "item" : "items"
        let copies = result.deleted.map { "`\($0.id)` (trash id `\($0.trashID)`)" }.joined(separator: pathSeparator)
        var parts = ["Deleted \(result.count) \(noun) of the Trash for good" + (copies.isEmpty ? "." : ": \(copies).")]
        if !result.missingIDs.isEmpty {
            let missing = result.missingIDs.map { "`\($0)`" }.joined(separator: pathSeparator)
            parts.append("No copy in the Trash has the id or the trash id \(missing).")
        }
        return joined(parts)
    }

    /// Gives the corrective of a refused trash: a read-only agent cannot go
    /// to the Trash (`Trash.readOnlyCorrective(id:noun:)`).
    ///
    /// - Parameter error: The error of the writer.
    /// - Returns: The corrective.
    static func trashRefusal(of error: AgentWriterError) -> String {
        guard case .readOnly(let id) = error else {
            return refusal(of: error)
        }
        return Trash.readOnlyCorrective(id: id, noun: AgentsAliases.agent.singular)
    }

    /// Gives the answer part of a trash that uncovered the copy of a lower
    /// layer.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - layer: The source of the layer of the copy that applies now.
    /// - Returns: The text.
    static func uncovered(id: String, layer: DotfolderStack.Source) -> String {
        "The copy of `\(id)` in the \(layer) layer applies now."
    }

    /// Gives the answer of `enable agent` or `disable agent` for an agent
    /// that already has the state. The call wrote no file.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - isEnabled: `true` when the agent is on.
    /// - Returns: The text.
    static func alreadySwitched(_ id: String, isEnabled: Bool) -> String {
        "The agent `\(id)` is already \(isEnabled ? "on" : "off"). No file changed."
    }

    /// Gives the answer of `edit agent` for a call with no `content` and no
    /// separate field. The call wrote no file.
    ///
    /// - Parameter id: The id of the agent.
    /// - Returns: The text.
    static func nothingToEdit(_ id: String) -> String {
        "The call gives no change for the agent `\(id)`. No file changed. "
            + "Give `content`, or a field to change: `name`, `description`, `model`, `color`, `background` or `body`."
    }

    /// Gives the answer of `tag agent` or `untag agent` that changes no
    /// tag. The call wrote no file.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - adds: `true` for `tag agent`.
    /// - Returns: The text.
    static func tagsUnchanged(_ id: String, adds: Bool) -> String {
        "The agent `\(id)` \(adds ? "already has each tag" : "has none of the tags"). No file changed."
    }

    /// Gives the corrective for a write that the writer refused.
    ///
    /// - Parameter error: The error of the writer.
    /// - Returns: The message of the error, after the code of the endpoint
    ///   when the endpoint gives the error a code of its own:
    ///   `INVALID_AGENT` when the fields of the call do not go together, the
    ///   new file has a finding, or a tag cannot be removed; and the shared
    ///   codes of the tags design, `UNEDITABLE_FILE`, `INVALID_TAGS` and
    ///   `FILE_FAILED`.
    static func refusal(of error: AgentWriterError) -> String {
        guard let code = error.endpointCode else {
            return error.message
        }
        return "\(code): \(error.message)"
    }

    /// Gives the corrective for a `layer` value that is not a write layer.
    ///
    /// - Parameter name: The refused value.
    /// - Returns: The text, which names each write layer.
    static func invalidLayer(_ name: String) -> String {
        let layers = AgentWriteLayer.names(quotedWith: "`")
        return "The layer `\(name)` is not valid. Give \(layers), or leave it out."
    }

    /// Gives the report of the new catalog for one agent after a write of
    /// its `AGENT.md`.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - catalog: The catalog after the reload.
    /// - Returns: The diagnostics of the catalog that name `id`, one line
    ///   each. When the catalog does not hold the agent (a skip), the text
    ///   says so first, thus the model can correct the file.
    static func catalogReport(of id: String, in catalog: AgentCatalog) -> String {
        let lines = catalog.diagnostics.filter { $0.agent == id }.map(line(of:))
        guard catalog.definition(named: id) != nil else {
            return (["The agent `\(id)` is not in the catalog. Correct the file with 'edit agent':"] + lines)
                .joined(separator: "\n")
        }
        guard !lines.isEmpty else {
            return "The agent `\(id)` is in the catalog with no diagnostics."
        }
        return (["The agent `\(id)` is in the catalog with these diagnostics:"] + lines).joined(separator: "\n")
    }

    /// Gives the answer part of a write that does not change the catalog
    /// content of the agent.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - layer: The layer of the write.
    ///   - catalog: The catalog after the reload.
    /// - Returns: ``catalogUnchanged``. When a copy of a different layer
    ///   holds the id in the catalog, the text also names the layer that
    ///   wins.
    static func unchanged(id: String, layer: AgentWriteLayer, in catalog: AgentCatalog) -> String {
        guard let winner = catalog.definition(named: id)?.layer.source, winner != layer.source else {
            return catalogUnchanged
        }
        return "The catalog did not change: the copy in the \(winner) layer wins."
    }

    /// Joins the parts of an answer with a blank line.
    ///
    /// - Parameter parts: The parts, in answer order.
    /// - Returns: The answer.
    static func joined(_ parts: [String]) -> String {
        parts.joined(separator: partSeparator)
    }

    /// Gives the line of one diagnostic. Each line of the answer of
    /// `list diagnostics` (``AgentsToolText/diagnosticsListing(of:)``) starts
    /// with it.
    ///
    /// - Parameter diagnostic: The diagnostic.
    /// - Returns: `- <SEVERITY> <CODE>: <message>`, with the severity of the
    ///   catalog contract: `ERROR`, `WARNING` or `ADVISORY`.
    static func line(of diagnostic: AgentDiagnostic) -> String {
        line(of: CatalogDiagnostic(diagnostic))
    }

    /// Gives the line of one diagnostic of the catalog contract.
    ///
    /// - Parameter diagnostic: The diagnostic.
    /// - Returns: `- <SEVERITY> <CODE>: <message>`.
    static func line(of diagnostic: CatalogDiagnostic) -> String {
        "- \(diagnostic.severity.rawValue) \(diagnostic.code): \(diagnostic.message)"
    }
}
