import FoundationModelsExtras
import Yams

/// The fields of an `AGENT.md` that the `agents` endpoint writes (D190), and
/// that `enable agent` and `disable agent` of the `agents` tool write. A field
/// that is `nil` does not change.
struct AgentFileFields: Sendable {
    /// The `name` key: the display name.
    var name: String?

    /// The `description` key.
    var description: String?

    /// The `model` key.
    var model: String?

    /// The `color` key.
    var color: String?

    /// The `background` key.
    var background: Bool?

    /// The `enabled` key: `false` turns the agent off.
    var enabled: Bool?

    /// The Markdown body, or `nil` for no change.
    var body: String?

    /// `true` when no field changes.
    var isEmpty: Bool {
        !changesKeys && body == nil
    }

    /// `true` when a key of the frontmatter changes.
    var changesKeys: Bool {
        name != nil || description != nil || model != nil || color != nil || background != nil || enabled != nil
    }
}

/// Makes and changes the text of an `AGENT.md` from its fields.
///
/// The `agents` GraphQL endpoint edits an agent by its fields, not by the
/// full text of the file. This type turns the fields into the full text, and
/// `AgentWriter` then writes that text, the same as for the `add agent` and
/// `edit agent` operations of the `agents` tool.
enum AgentFileText {
    /// The fence line that opens and closes the frontmatter block.
    private static let fence = "---"

    /// Each text key of ``AgentFileFields``, in the order of a new file.
    private static let textKeys: [(key: String, value: KeyPath<AgentFileFields, String?>)] = [
        ("name", \.name), ("description", \.description), ("model", \.model), ("color", \.color),
    ]

    /// Each boolean key of ``AgentFileFields``, in the order of a new file.
    private static let flagKeys: [(key: String, value: KeyPath<AgentFileFields, Bool?>)] = [
        ("background", \.background), (FrontmatterEnablement.key, \.enabled),
    ]

    /// The text of a new `AGENT.md`: a frontmatter block with each field
    /// that is not `nil`, and then the body.
    ///
    /// - Parameter fields: The fields of the new agent.
    /// - Returns: The full text of the file.
    /// - Throws: An error of the YAML emitter.
    static func make(_ fields: AgentFileFields) throws -> String {
        try changed((frontmatter: nil, body: ""), with: fields) ?? ""
    }

    /// The text of an existing `AGENT.md` with the fields that are not `nil`.
    ///
    /// A change of a frontmatter field writes the frontmatter again from its
    /// YAML node, thus the other keys stay, in their order. A change of the
    /// body only keeps the frontmatter text as it is. With no new body, the
    /// body text stays as it is.
    ///
    /// - Parameters:
    ///   - current: The frontmatter text and the body of the current file.
    ///   - fields: The new fields.
    /// - Returns: The full new text, or `nil` when the frontmatter is not a
    ///   YAML mapping, thus a key cannot change.
    /// - Throws: An error of the YAML emitter.
    static func changed(
        _ current: (frontmatter: String?, body: String), with fields: AgentFileFields
    ) throws -> String? {
        var frontmatter = current.frontmatter ?? ""
        if fields.changesKeys {
            guard var mapping = topLevelMapping(of: frontmatter) else {
                return nil
            }
            for (key, value) in textKeys {
                if let text = fields[keyPath: value] {
                    mapping[key] = quoted(text)
                }
            }
            for (key, value) in flagKeys {
                if let flag = fields[keyPath: value] {
                    mapping[key] = Node(flag ? "true" : "false", Tag(.bool))
                }
            }
            frontmatter = try Yams.serialize(node: .mapping(mapping))
        }
        return joined(frontmatter: frontmatter, body: fields.body.map(endingWithNewline) ?? current.body)
    }

    /// The top-level mapping of a frontmatter, with the rule of
    /// ``AgentFrontmatter/decode(_:)``: a text that does not parse is read
    /// again with its `description:` value in quotes. Thus a key of each file
    /// that loads can change.
    ///
    /// - Parameter frontmatter: The YAML text between the fences.
    /// - Returns: The mapping, empty for an empty text, or `nil` when the text
    ///   is not a YAML mapping.
    private static func topLevelMapping(of frontmatter: String) -> Node.Mapping? {
        if case .mapping(let mapping)? = try? Yams.compose(yaml: frontmatter) ?? .mapping([:]) {
            return mapping
        }
        guard let retried = DescriptionColonRetry.quotingDescription(in: frontmatter),
            case .mapping(let mapping)? = try? Yams.compose(yaml: retried)
        else {
            return nil
        }
        return mapping
    }

    /// A scalar node of `text` that the emitter writes in double quotes,
    /// thus each text reads back as the same string.
    ///
    /// - Parameter text: The text.
    /// - Returns: The node.
    private static func quoted(_ text: String) -> Node {
        Node(text, Tag(.str), .doubleQuoted)
    }

    /// The frontmatter block and the body as one text.
    ///
    /// - Parameters:
    ///   - frontmatter: The YAML text between the fences.
    ///   - body: The body.
    /// - Returns: The full text of the file.
    private static func joined(frontmatter: String, body: String) -> String {
        "\(fence)\n\(endingWithNewline(frontmatter))\(fence)\n\(body)"
    }

    /// A text with a newline at its end. An empty text stays empty.
    ///
    /// - Parameter text: The text.
    /// - Returns: The text with the newline.
    private static func endingWithNewline(_ text: String) -> String {
        text.isEmpty || text.hasSuffix("\n") ? text : text + "\n"
    }
}
