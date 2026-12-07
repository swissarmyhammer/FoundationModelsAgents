import FoundationModelsExtras
import FoundationModelsSkills

// The metadata that an agent gives to the one search of the metadata registry.
// The registry owns the query syntax. This package only converts its values.

extension MetadataValue {
    /// Converts a YAML value, case by case.
    ///
    /// - Parameter value: The YAML value.
    init(_ value: YAMLValue) {
        switch value {
        case .string(let text): self = .text(text)
        case .int(let number): self = .number(Double(number))
        case .double(let number): self = .number(number)
        case .bool(let flag): self = .bool(flag)
        case .array(let elements): self = .list(elements.map(MetadataValue.init))
        case .dictionary(let map): self = .map(map.mapValues(MetadataValue.init))
        case .null: self = .null
        }
    }
}

extension AgentFrontmatter {
    /// Each key of the frontmatter with its value. A key that this package
    /// decodes has its decoded value, thus the comma-separated text of `tools`
    /// is a list.
    var metadataValues: [String: MetadataValue] {
        let decoded = AgentFrontmatterField.byKey.compactMapValues { field -> MetadataValue? in
            switch field {
            case .text(let property): self[keyPath: property].map(MetadataValue.text)
            case .list(let property): self[keyPath: property].map { .list($0.map(MetadataValue.text)) }
            case .wholeNumber(let property): self[keyPath: property].map { .number(Double($0)) }
            case .flag(let property): self[keyPath: property].map(MetadataValue.bool)
            }
        }
        let others = unsupportedFields.merging(unknownFields) { known, _ in known }
        return decoded.merging(others.mapValues(MetadataValue.init)) { known, _ in known }
    }

    /// The tags of the agent: those of the key `tags`, then those of `tags` in
    /// the map `metadata`. Each one is a list or a comma-separated text.
    var tags: [String] {
        var sources = [unknownFields[SearchMetadata.Key.tags]]
        if case .dictionary(let metadata)? = unknownFields[SearchMetadata.metadataKey] {
            sources.append(metadata[SearchMetadata.Key.tags])
        }
        return sources.flatMap { source -> [String] in
            switch source {
            case .string(let text): AgentFrontmatterReader.entries(inCommaSeparated: text)
            case .array(let elements): elements.compactMap { if case .string(let tag) = $0 { tag } else { nil } }
            default: []
            }
        }
    }
}

extension SearchMetadata {
    /// The key of the layer that gave an agent.
    private static let layerKey = "layer"

    /// The key that tells if an agent is on.
    private static let enabledKey = "enabled"

    /// The frontmatter key of the map that can also hold tags.
    static let metadataKey = "metadata"

    /// The noun of the cross reference to the marketplace of an agent.
    private static let marketplaceNoun = "marketplace"

    /// Makes the metadata of one agent: its frontmatter, then the facts of the
    /// catalog, which win over a frontmatter key of the same name. The dates
    /// of the file apply only when the frontmatter has no such date.
    ///
    /// - Parameters:
    ///   - definition: The agent.
    ///   - dates: The dates of the file of the agent, or `nil`.
    init(_ definition: AgentDefinition, dates: FileDates?) {
        let facts: [String: MetadataValue] = [
            Key.name: .text(definition.displayName),
            Self.layerKey: .text(CatalogLayer.Name(definition.layer.source).rawValue),
            Self.enabledKey: .bool(definition.isEnabled)
        ]
        var values = definition.frontmatter.metadataValues.filter { key, _ in facts[key.lowercased()] == nil }
        values.merge(facts) { _, fact in fact }
        let tags = definition.frontmatter.tags
        if !tags.isEmpty {
            values[Key.tags] = .list(tags.map(MetadataValue.text))
        }
        let keys = Set(values.filter { $0.value != .null }.keys.map { $0.lowercased() })
        for (key, date) in [(Key.created, dates?.created), (Key.updated, dates?.updated)] where !keys.contains(key) {
            values[key] = date.map(MetadataValue.date)
        }
        self.init(
            values,
            references: definition.marketplace.map { [MetadataReference(noun: Self.marketplaceNoun, id: $0.id)] } ?? [])
    }
}
