import Foundation
import FoundationModelsExtras

// The change of single fields of an `AGENT.md`. The `updateAgent` mutation of
// the `agents` endpoint, and the `enable agent` and `disable agent` operations
// of the `agents` tool, use this one implementation.

extension AgentWriter {
    /// Writes the given fields into the `AGENT.md` of an agent. Each other key
    /// of the frontmatter stays, and the body stays when the fields have none.
    ///
    /// When the file already has the state that ``AgentFileFields/enabled``
    /// asks for, the key does not change. An absent key is on. A value that is
    /// not `true` or `false` is not a state, thus the write corrects it.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - fields: The new fields.
    ///   - layer: The target layer.
    /// - Returns: The URL of the document, or an empty list when there is
    ///   nothing to change. The call then writes no file.
    /// - Throws: `unreadableFrontmatter` when a key cannot change,
    ///   `invalidFile` when the change breaks the file, or an error of
    ///   ``documentText(of:in:)`` or of ``edit(id:document:content:layer:)``.
    func change(
        id: String, with fields: AgentFileFields, in layer: AgentWriteLayer
    ) throws(AgentWriterError) -> [URL] {
        guard !fields.isEmpty else {
            return []
        }
        let current = try documentText(of: id, in: layer)
        let document = FrontmatterDocument.split(text: current)
        var changes = fields
        if let enabled = fields.enabled {
            guard let frontmatter = document.frontmatter.flatMap(AgentFrontmatter.decode) else {
                throw .unreadableFrontmatter(id)
            }
            let state: FrontmatterEnablement = enabled ? .enabled : .disabled
            if frontmatter.enablement == state {
                changes.enabled = nil
            }
        }
        guard !changes.isEmpty else {
            return []
        }
        let changed: String?
        do {
            changed = try AgentFileText.changed(document, with: changes)
        } catch {
            throw .writeFailed(String(describing: error))
        }
        guard let text = changed else {
            throw .unreadableFrontmatter(id)
        }
        try Self.checkFindings(of: text, id: id, replacing: current)
        return try edit(id: id, content: text, layer: layer)
    }

    /// Refuses a new file that the rule table gives a finding of the
    /// severity `warning` or `skip` for, when the current file does not have
    /// the same finding. Thus a change does not break a valid agent, and a
    /// finding that the file had before does not stop a different change.
    ///
    /// The finding of an agent that is off is an advisory, thus it does not
    /// stop a change of the `enabled` key.
    ///
    /// - Parameters:
    ///   - text: The full text of the new file.
    ///   - id: The id of the agent.
    ///   - current: The full text of the current file, or `nil` for a new
    ///     agent.
    /// - Throws: `invalidID`, or `invalidFile` with each new finding.
    static func checkFindings(
        of text: String, id: String, replacing current: String?
    ) throws(AgentWriterError) {
        let isDefault = id == AgentCatalog.defaultAgentID
        guard isDefault || AgentDefinitionRules.isValidID(id) else {
            throw .invalidID(id)
        }
        let findings = { (text: String) -> [AgentFinding]? in
            FrontmatterDocument.split(text: text).frontmatter.flatMap(AgentFrontmatter.decode).map { frontmatter in
                AgentDefinitionRules.findings(id: id, frontmatter: frontmatter, checksName: !isDefault)
                    .filter { $0.severity != .advisory }
            }
        }
        guard let new = findings(text) else {
            throw .invalidFile(id: id, findings: ["the frontmatter of the new AGENT.md cannot be read"])
        }
        let old = Set((current.flatMap(findings) ?? []).map(\.code))
        let added = new.filter { !old.contains($0.code) }
        guard added.isEmpty else {
            throw .invalidFile(id: id, findings: added.map(\.message))
        }
    }
}
