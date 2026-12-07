import Foundation
import FoundationModelsExtras

// The writes of an agent from the full text of a file or from separate fields.
// The `addAgent` and `updateAgent` mutations of the `agents` endpoint, and the
// `add agent`, `edit agent`, `enable agent` and `disable agent` operations of
// the `agents` tool, use this one implementation.

extension AgentWriter {
    /// Writes a new agent from the full text of its `AGENT.md`, or from its
    /// separate fields. The findings rule (``checkFindings(of:id:replacing:in:)``)
    /// always applies to the separate fields.
    ///
    /// - Parameters:
    ///   - id: The id of the new agent.
    ///   - content: The full text of the `AGENT.md`, or `nil` for the fields.
    ///   - fields: The separate fields. An agent with no name gets its id as
    ///     the display name.
    ///   - layer: The target layer.
    ///   - refusesFindings: Whether the findings rule also applies to
    ///     `content`. The endpoint gives `true`. The tool gives `false`: it
    ///     writes the text and reports the diagnostics.
    /// - Returns: The URL of the document that the add wrote.
    /// - Throws: `contentWithFields`, `missingDescription`, `invalidFile`, or
    ///   an error of ``add(id:content:layer:)``.
    func add(
        id: String, content: String?, fields: AgentFileFields, layer: AgentWriteLayer, refusesFindings: Bool
    ) throws(AgentWriterError) -> [URL] {
        if let content {
            guard fields.isEmpty else {
                throw .contentWithFields
            }
            if refusesFindings {
                try Self.checkFindings(of: content, id: id, replacing: nil, in: targetLayer(layer))
            }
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
            throw .writeFailed(String(describing: error))
        }
        try Self.checkFindings(of: text, id: id, replacing: nil, in: targetLayer(layer))
        return try add(id: id, content: text, layer: layer)
    }

    /// Changes an agent with the full text of one file, or with separate
    /// fields of its `AGENT.md`.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - content: The full text of the file, or `nil` for the fields.
    ///   - path: The path of the file that `content` replaces, relative to
    ///     the agent folder, or `nil` for `AGENT.md`.
    ///   - fields: The separate fields, for ``change(id:with:in:)``.
    ///   - layer: The target layer.
    ///   - refusesFindings: Whether the findings rule
    ///     (``checkFindings(of:id:replacing:in:)``) also applies to a `content`
    ///     for the `AGENT.md`. The endpoint gives `true`. The tool gives
    ///     `false`: it writes the text and reports the diagnostics.
    /// - Returns: The URL of the file, or an empty list when there is nothing
    ///   to change. The call then writes no file.
    /// - Throws: `contentWithFields`, `pathWithoutContent`, `invalidFile`, or
    ///   an error of ``edit(id:document:content:layer:)`` or of
    ///   ``change(id:with:in:)``.
    func edit(
        id: String, content: String?, path: String?, fields: AgentFileFields, layer: AgentWriteLayer,
        refusesFindings: Bool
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
        if refusesFindings, Self.isAgentDocument(path) {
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
        try Self.checkFindings(of: text, id: id, replacing: current, in: targetLayer(layer))
        return try edit(id: id, content: text, layer: layer)
    }

    /// Refuses a new file that the rule table gives a finding of the
    /// severity `warning` or `skip` for, when the current file does not have
    /// the same finding. Thus a change does not break a valid agent, and a
    /// finding that the file had before does not stop a different change.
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
    /// - Throws: `invalidID`, or `invalidFile` with each new finding.
    static func checkFindings(
        of text: String, id: String, replacing current: String?, in layer: DotfolderStack.Layer
    ) throws(AgentWriterError) {
        let isDefault = id == AgentCatalog.defaultAgentID
        guard isDefault || AgentDefinitionRules.isValidID(id) else {
            throw .invalidID(id)
        }
        let findings = { (text: String) -> [AgentFinding]? in
            let document = FrontmatterDocument.split(text: text)
            return document.frontmatter.flatMap(AgentFrontmatter.decode).map { frontmatter in
                AgentDefinitionRules.findings(
                    id: id, frontmatter: frontmatter, body: document.body, in: layer, checksName: !isDefault
                )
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
