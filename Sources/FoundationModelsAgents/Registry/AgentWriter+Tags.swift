import Foundation
import FoundationModelsExtras

// The tags of an agent (`docs/SHARED-SURFACES.md` of FoundationModelsExtras,
// section "Tags"):
//
// - A WRITABLE agent, which the user layer or the project layer holds, keeps
//   its tags in the top-level key `tags` of its own `AGENT.md`. Each write of
//   it is ONE call of `CatalogTags.write` (`AgentWriter.change(id:with:tags:in:)`):
//   the field changes and the tags in one line edit, and a removed tag also
//   from the facts entry. Extras orders the writes; this package orders none.
// - A READ-ONLY agent, which only a `defaults` or a marketplace layer holds,
//   takes no write to its file. Its tags go to the facts file of the highest
//   user layer (`CatalogFactsLocation`), through `CatalogItemFacts`. An untag
//   of a tag that the read-only FILE has refuses the whole call, also when the
//   facts entry has the same tag.
//
// `tag agent`, `untag agent` and `edit agent` of the tool and `updateAgent` of
// the endpoint write through these functions, thus the two obey one rule.

extension TagEdit {
    /// Whether the edit adds no tag and removes no tag.
    var isEmpty: Bool {
        add.isEmpty && remove.isEmpty
    }
}

extension AgentWriter {
    /// Checks the tags of a call (`CatalogTags.edit(add:remove:)`).
    ///
    /// - Parameters:
    ///   - add: The tags to add.
    ///   - remove: The tags to remove.
    /// - Returns: The checked edit.
    /// - Throws: `invalidTags` for an empty tag or a tag in both lists.
    static func tagEdit(add: [String], remove: [String]) throws(AgentWriterError) -> TagEdit {
        do {
            return try CatalogTags.edit(add: add, remove: remove)
        } catch {
            throw .invalidTags(error)
        }
    }

    /// Whether only read-only layers hold an agent of the catalog: no
    /// writable layer holds it, and the catalog has it.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - catalog: The current catalog of the registry of the writer.
    /// - Returns: `true` for an agent of a `defaults` or a marketplace layer
    ///   only.
    func isReadOnly(_ id: String, in catalog: AgentCatalog) -> Bool {
        layers(holding: id).isEmpty && catalog.definition(named: id) != nil
    }

    /// Writes a tag change of a read-only agent into the facts file of the
    /// highest user layer. The file of the agent takes no write.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - tags: The tag change.
    ///   - catalog: The current catalog, which holds the read-only file of
    ///     the agent.
    /// - Returns: The facts file when it changed, or an empty list.
    /// - Throws: `readOnly` when the catalog does not hold the agent,
    ///   `readOnlyFileTag` for a removal of a tag of the read-only file,
    ///   `noFactsFile` with no user layer, `uneditableFactsFile` or
    ///   `fileFailed` for a facts file that cannot take the write.
    func writeFacts(id: String, tags: TagEdit, in catalog: AgentCatalog) throws(AgentWriterError) -> [URL] {
        guard let definition = catalog.definition(named: id) else {
            throw .readOnly(id)
        }
        if let tag = tags.remove.first(where: { tag in definition.fileTags.contains { TagKey.isSame($0, as: tag) } }) {
            throw .readOnlyFileTag(id: id, tag: tag)
        }
        guard let facts = CatalogFactsLocation.agentFacts(in: localLayers) else {
            throw .noFactsFile(id)
        }
        let before = facts.facts(of: id)
        do {
            if !tags.add.isEmpty {
                try facts.addTags(tags.add, to: id)
            }
            if !tags.remove.isEmpty {
                try facts.removeTags(tags.remove, from: id)
            }
        } catch {
            throw Self.factsError(error, file: facts.fileURL)
        }
        return facts.facts(of: id) != before ? [facts.fileURL] : []
    }

    /// Whether a removal names a tag that only the nested `metadata.tags` of
    /// a frontmatter has, not its top-level key `tags`. The line edit cannot
    /// change a nested key (rule d2).
    ///
    /// - Parameters:
    ///   - tags: The tags to remove.
    ///   - frontmatter: The frontmatter text of the file.
    /// - Returns: `true` when one of the tags is only in `metadata.tags`.
    static func hasNestedOnlyTag(in tags: [String], of frontmatter: String) -> Bool {
        guard let decoded = AgentFrontmatter.decode(frontmatter) else {
            return false
        }
        let nested = decoded.tagRead.nestedTags
        let top = CatalogTags.fileTags(of: decoded.tagsValue).tags
        return tags.contains { tag in
            nested.contains { TagKey.isSame($0, as: tag) } && !top.contains { TagKey.isSame($0, as: tag) }
        }
    }

    /// Gives the error of the writer for an error of the facts file.
    ///
    /// - Parameters:
    ///   - error: The error of `CatalogItemFacts`.
    ///   - file: The facts file.
    /// - Returns: `uneditableFactsFile` (`UNEDITABLE_FILE`) for a refused
    ///   line edit, or `fileFailed` (`FILE_FAILED`).
    private static func factsError(_ error: CatalogItemFactsError, file: URL) -> AgentWriterError {
        switch error {
        case .notEditable(let refusal):
            .uneditableFactsFile(file: file.path, reason: refusal.message)
        case .unreadable(let reason), .unwritable(let reason):
            .fileFailed(TagWriteError.notWritten(file: file, reason: reason).message)
        }
    }
}
