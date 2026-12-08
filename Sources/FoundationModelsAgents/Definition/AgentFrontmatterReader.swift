import FoundationModelsExtras

/// Reads the top-level mapping of one agent frontmatter into
/// `AgentFrontmatter`.
///
/// The reader puts each tier 1 and tier 2 key into its field, the key `tags`
/// into `tagsValue`, each tier 3 key into `unsupportedFields`, and each other
/// key into `unknownFields`.
/// `FrontmatterEnablement` of FoundationModelsExtras reads `enabled`. A
/// value of the wrong type is left out, and the reader records its key in
/// `wrongTypeKeys`. The reader reads the keys in sorted order, thus the
/// recorded keys are in sorted order.
struct AgentFrontmatterReader {
    /// The frontmatter that the reader fills in.
    private var frontmatter = AgentFrontmatter()

    /// The reader of the typed values. It records each key of the wrong
    /// type.
    private var values = FrontmatterValueReader()

    /// Reads `fields` into a new frontmatter.
    ///
    /// - Parameter fields: The top-level mapping of the frontmatter.
    /// - Returns: The frontmatter, with the key of each value of the wrong
    ///   type in `wrongTypeKeys`.
    static func read(_ fields: [String: YAMLValue]) -> AgentFrontmatter {
        var reader = AgentFrontmatterReader()
        reader.frontmatter.enablement = FrontmatterEnablement(mapping: .dictionary(fields))
        for (key, value) in fields.sorted(by: { $0.key < $1.key }) {
            reader.read(value, forKey: key)
        }
        reader.frontmatter.wrongTypeKeys = reader.values.wrongTypeKeys
        return reader.frontmatter
    }

    /// Puts `value` into the field of `key`.
    ///
    /// - Parameters:
    ///   - value: The value of the key.
    ///   - key: The key as the file writes it.
    private mutating func read(_ value: YAMLValue, forKey key: String) {
        if let field = AgentFrontmatterField.byKey[key] {
            read(value, into: field, key: key)
        } else if AgentFrontmatter.unsupportedKeys.contains(key) {
            frontmatter.unsupportedFields[key] = value
        } else if key == CatalogTags.key {
            frontmatter.tagsValue = value
        } else if key == FrontmatterEnablement.key {
            // `read(_:)` reads `enabled` with the rule of Extras.
        } else {
            frontmatter.unknownFields[key] = value
        }
    }

    /// Puts `value` into the property of a tier 1 or tier 2 field.
    ///
    /// - Parameters:
    ///   - value: The value of the key.
    ///   - field: The field of the key.
    ///   - key: The key as the file writes it, for `wrongTypeKeys`.
    private mutating func read(_ value: YAMLValue, into field: AgentFrontmatterField, key: String) {
        switch field {
        case .text(let property): frontmatter[keyPath: property] = values.text(value, for: key)
        case .list(let property): frontmatter[keyPath: property] = values.list(value, for: key)
        case .wholeNumber(let property): frontmatter[keyPath: property] = values.wholeNumber(value, for: key)
        case .flag(let property): frontmatter[keyPath: property] = values.flag(value, for: key)
        }
    }
}
