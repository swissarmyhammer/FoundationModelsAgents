import FoundationModelsExtras

/// Reads the top-level mapping of one schedule frontmatter into
/// `ScheduleFrontmatter`.
///
/// The reader puts each known key into its field, and each other key into
/// `unknownFields`. `FrontmatterEnablement` of FoundationModelsExtras reads
/// `enabled`. A value of the wrong type is left out, and the reader records
/// its key in `wrongTypeKeys`. The reader reads the keys in sorted order,
/// thus the recorded keys are in sorted order.
struct ScheduleFrontmatterReader {
    /// The frontmatter that the reader fills in.
    private var frontmatter = ScheduleFrontmatter()

    /// The reader of the typed values. It records each key of the wrong
    /// type.
    private var values = FrontmatterValueReader()

    /// Reads `fields` into a new frontmatter.
    ///
    /// - Parameter fields: The top-level mapping of the frontmatter.
    /// - Returns: The frontmatter, with the key of each value of the wrong
    ///   type in `wrongTypeKeys`.
    static func read(_ fields: [String: YAMLValue]) -> ScheduleFrontmatter {
        var reader = ScheduleFrontmatterReader()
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
        guard let field = ScheduleFrontmatterField.byKey[key] else {
            // `read(_:)` reads `enabled` with the rule of Extras.
            if key != FrontmatterEnablement.key {
                frontmatter.unknownFields[key] = value
            }
            return
        }
        switch field {
        case .text(let property): frontmatter[keyPath: property] = values.text(value, for: key)
        case .list(let property): frontmatter[keyPath: property] = values.list(value, for: key)
        case .wholeNumber(let property): frontmatter[keyPath: property] = values.wholeNumber(value, for: key)
        }
    }
}
