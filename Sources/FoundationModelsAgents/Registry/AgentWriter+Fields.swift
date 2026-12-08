import Foundation
import FoundationModelsExtras

// The writes of an agent from the full text of a file or from separate fields.
// The `addAgent` and `updateAgent` mutations of the `agents` endpoint, and the
// `add agent`, `edit agent`, `enable agent` and `disable agent` operations of
// the `agents` tool, use this one implementation.

extension AgentWriter {
    /// Writes a new agent from the full text of its `AGENT.md`, or from its
    /// separate fields. A file with a finding of the findings rule
    /// (``checkFindings(of:id:replacing:in:)``) is refused.
    ///
    /// - Parameters:
    ///   - id: The id of the new agent.
    ///   - content: The full text of the `AGENT.md`, or `nil` for the fields.
    ///   - fields: The separate fields. An agent with no name gets its id as
    ///     the display name.
    ///   - layer: The target layer.
    /// - Returns: The URL of the document that the add wrote.
    /// - Throws: `contentWithFields`, `missingDescription`, `invalidFile`, or
    ///   an error of ``add(id:content:layer:)``.
    func add(
        id: String, content: String?, fields: AgentFileFields, layer: AgentWriteLayer
    ) throws(AgentWriterError) -> [URL] {
        if let content {
            guard fields.isEmpty else {
                throw .contentWithFields
            }
            try Self.checkFindings(of: content, id: id, replacing: nil, in: targetLayer(layer))
            return try add(id: id, content: content, layer: layer)
        }
        guard fields.description != nil else {
            throw .missingDescription
        }
        var newFields = fields
        newFields.name = fields.name ?? id
        newFields.body = fields.body ?? ""
        let text: String
        do {
            text = try AgentFileText.make(newFields)
        } catch {
            throw .uneditableFrontmatter(id: id, reason: AgentFileText.refusal(of: error, frontmatter: nil))
        }
        try Self.checkFindings(of: text, id: id, replacing: nil, in: targetLayer(layer))
        return try add(id: id, content: text, layer: layer)
    }

    /// Changes an agent with the full text of one file, or with separate
    /// fields of its `AGENT.md`. An `AGENT.md` with a new finding of the
    /// findings rule (``checkFindings(of:id:replacing:in:)``) is refused.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - content: The full text of the file, or `nil` for the fields.
    ///   - path: The path of the file that `content` replaces, relative to
    ///     the agent folder, or `nil` for `AGENT.md`.
    ///   - fields: The separate fields, for ``change(id:with:in:)``.
    ///   - layer: The target layer.
    /// - Returns: The URL of the file, or an empty list when there is nothing
    ///   to change. The call then writes no file.
    /// - Throws: `contentWithFields`, `pathWithoutContent`, `invalidFile`, or
    ///   an error of ``edit(id:document:content:layer:)`` or of
    ///   ``change(id:with:in:)``.
    func edit(
        id: String, content: String?, path: String?, fields: AgentFileFields, layer: AgentWriteLayer
    ) throws(AgentWriterError) -> [URL] {
        guard let content else {
            guard path == nil else {
                throw .pathWithoutContent
            }
            return try change(id: id, with: fields, in: layer)
        }
        guard fields.isEmpty else {
            throw .contentWithFields
        }
        if Self.isAgentDocument(path) {
            // A current file that cannot be read has no findings to compare.
            // The new text can then correct it.
            let current = try? documentText(of: id, in: layer)
            try Self.checkFindings(of: content, id: id, replacing: current, in: targetLayer(layer))
        }
        return try edit(id: id, document: path ?? Self.agentDocument, content: content, layer: layer)
    }

    /// Tells whether a path of a call names the `AGENT.md` of the agent.
    ///
    /// A `.` component names the same folder, and the file system of a Mac
    /// does not compare the case. Thus `./agent.md` is also the `AGENT.md`.
    ///
    /// - Parameter path: The path, relative to the agent folder, or `nil`.
    /// - Returns: `true` for `nil` and for a path of the `AGENT.md`.
    static func isAgentDocument(_ path: String?) -> Bool {
        guard let path else {
            return true
        }
        return path.split(separator: "/").filter { $0 != "." }.map { $0.lowercased() } == [agentDocument.lowercased()]
    }

    /// Writes the given fields into the `AGENT.md` of an agent. Only the lines
    /// of each changed key change (`AgentFileText`): each other byte of the
    /// file stays, with each comment, and the body stays when the fields have
    /// none.
    ///
    /// When the file already has the state that ``AgentFileFields/enabled``
    /// asks for, the key does not change. An absent key is on. A value that is
    /// not `true` or `false` is not a state, thus the write corrects it. A file
    /// with no frontmatter does not load, thus it has no state: the line edit
    /// adds the fences and the keys, as for each other field.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - fields: The new fields.
    ///   - layer: The target layer.
    /// - Returns: The URL of the document, or an empty list when there is
    ///   nothing to change. The call then writes no file.
    /// - Throws: `unreadableFrontmatter` when `enabled` changes and the
    ///   frontmatter is not a YAML mapping, `uneditableFrontmatter` when the line
    ///   edit refuses the change, `invalidFile` when the change breaks the
    ///   file, or an error of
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
        if let enabled = fields.enabled, let block = document.frontmatter {
            guard let frontmatter = AgentFrontmatter.decode(block) else {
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
        let text: String
        do {
            text = try AgentFileText.changed(current, with: changes)
        } catch {
            let reason = AgentFileText.refusal(of: error, frontmatter: document.frontmatter)
            throw .uneditableFrontmatter(id: id, reason: reason)
        }
        try Self.checkFindings(of: text, id: id, replacing: current, in: targetLayer(layer))
        return try edit(id: id, content: text, layer: layer)
    }

    /// Refuses a new file that the rule table gives a finding of the
    /// severity `warning` or `skip` for, when the current file does not have
    /// the same finding. Thus a change does not break a valid agent, and a
    /// finding that the file had before does not stop a different change.
    ///
    /// A current file with no frontmatter has the findings of an empty
    /// frontmatter, because the line edit reads it so. Thus a write that adds
    /// the frontmatter is not refused for a key that the file did not have
    /// before, for example `name` or `description`.
    ///
    /// The finding of an agent that is off is an advisory, thus it does not
    /// stop a change of the `enabled` key. The check of the body does not
    /// depend on that key, thus an agent with a broken body can be turned on
    /// and off.
    ///
    /// - Parameters:
    ///   - text: The full text of the new file.
    ///   - id: The id of the agent.
    ///   - current: The full text of the current file, or `nil` for a new
    ///     agent.
    ///   - layer: The target layer. The trust of the body comes from it.
    /// - Throws: `invalidID`, `reservedID`, or `invalidFile` with each new finding.
    static func checkFindings(
        of text: String, id: String, replacing current: String?, in layer: DotfolderStack.Layer
    ) throws(AgentWriterError) {
        try checkWritable(id)
        let isDefault = id == AgentCatalog.defaultAgentID
        let findings = { (frontmatter: String?, body: String) -> [AgentFinding]? in
            frontmatter.flatMap(AgentFrontmatter.decode).map { frontmatter in
                AgentDefinitionRules.findings(
                    id: id, frontmatter: frontmatter, body: body, in: layer, checksName: !isDefault
                )
                .filter { $0.severity != .advisory }
            }
        }
        let newDocument = FrontmatterDocument.split(text: text)
        guard let new = findings(newDocument.frontmatter, newDocument.body) else {
            throw .invalidFile(id: id, findings: ["the frontmatter of the new AGENT.md cannot be read"])
        }
        let oldFindings = current.flatMap { current in
            let document = FrontmatterDocument.split(text: current)
            return findings(document.frontmatter ?? "", document.body)
        }
        let old = Set((oldFindings ?? []).map(\.code))
        let added = new.filter { !old.contains($0.code) }
        guard added.isEmpty else {
            throw .invalidFile(id: id, findings: added.map(\.message))
        }
    }
}
