import FoundationModelsExtras
import Marketplace

// The tags of an agent file, with the one reader of Extras
// (`docs/SHARED-SURFACES.md` of FoundationModelsExtras, section "Tags",
// rules d2 and u). This package reads no tag value by itself.

extension AgentFrontmatter {
    /// The read of the tags of the file: the top-level key `tags`, and an
    /// old nested `metadata.tags` (`CatalogTags.fileTags(inFrontmatter:file:)`).
    ///
    /// - Returns: The tags of the two keys once by key, the tags of
    ///   `metadata.tags`, and the text of each `INVALID_TAGS` advisory.
    var tagRead: (tags: [String], nestedTags: [String], diagnostics: [String]) {
        var keys: [String: YAMLValue] = [:]
        keys[CatalogTags.key] = tagsValue
        keys[CatalogTags.metadataKey] = unknownFields[CatalogTags.metadataKey]
        return CatalogTags.fileTags(inFrontmatter: YAMLValue.dictionary(keys), file: MarketplaceLayer.agentDocumentName)
    }

    /// The tags of the file: those of the key `tags`, then those of
    /// `metadata.tags`, once by `TagKey`. One text is one tag.
    var fileTags: [String] {
        tagRead.tags
    }
}
