import Foundation
import FoundationModelsExtras
import Marketplace

/// One finding of the rule table before it gets a file: a code, a severity
/// and a message.
struct AgentFinding: Sendable, Equatable {
    /// What the finding is about.
    let code: AgentDiagnostic.Code

    /// How serious the finding is.
    let severity: AgentDiagnostic.Severity

    /// The text of the finding.
    let message: String

    /// Makes the diagnostic of this finding for one file.
    ///
    /// - Parameters:
    ///   - agent: The id of the agent, or `nil` when it is not known.
    ///   - provenance: The file that the finding is about.
    /// - Returns: The diagnostic.
    func diagnostic(agent: String?, provenance: AgentDiagnostic.Provenance) -> AgentDiagnostic {
        AgentDiagnostic(code: code, severity: severity, agent: agent, provenance: provenance, message: message)
    }
}

/// The rule table, for the rules that one file can break by itself.
///
/// The rules that need the tool catalog, the skills registry, or the profile
/// are not here. Later layers apply them.
enum AgentDefinitionRules {
    /// One rule over a frontmatter. It gets the id (the folder name) and the
    /// frontmatter, and gives its findings in order.
    typealias Rule = @Sendable (String, AgentFrontmatter) -> [AgentFinding]

    /// The one character other than a letter or a digit that an id can hold.
    static let hyphen: Character = "-"

    /// Two hyphens in sequence, which an id must not hold.
    static let doubledHyphen = "\(hyphen)\(hyphen)"

    /// The text of the advisory for an agent with `enabled: false`.
    static let disabledMessage = "the agent is turned off ('\(FrontmatterEnablement.key): false')"

    /// The frontmatter rules, in the order of their findings: the warnings
    /// first, then the advisories. The access key warnings come before each
    /// other warning, thus an incorrect `disallowedTools` is the first
    /// finding.
    static let frontmatterRules: [Rule] = [accessKeyFindings, nameFindings] + rulesAfterName

    /// The frontmatter rules of a document whose `name` is a display name:
    /// each rule of `frontmatterRules` other than the `name` rule, in the
    /// same order.
    static let displayNameRules: [Rule] = [accessKeyFindings] + rulesAfterName

    /// The frontmatter rules that come after the `name` rule, in the order
    /// of their findings.
    private static let rulesAfterName: [Rule] = [
        descriptionFindings,
        modelFindings,
        unsupportedKeyFindings,
        backgroundFindings,
        wrongTypeFindings,
        noteFindings,
        tagsFindings,
        unknownKeyFindings,
        enabledFindings
    ]

    /// The skip for a file with no frontmatter block, or with a frontmatter
    /// that did not decode after the retry.
    static let noFrontmatterFinding = AgentFinding(
        code: .noFrontmatter, severity: .skip,
        message: "the file has no frontmatter block, or the frontmatter did not decode; the file is skipped")

    /// The ids that are names of settings folders of the root settings
    /// folder. They are valid ids, but they are not agents.
    static let reservedIDs: Set<String> = ["skills", "profiles", ScheduleLayerScan.directoryName]

    /// Tells if `id` is a reserved id: the name of a settings folder.
    ///
    /// - Parameter id: The name of the folder.
    /// - Returns: `true` when the id is in ``reservedIDs``.
    static func isReservedID(_ id: String) -> Bool {
        reservedIDs.contains(id)
    }

    /// The rule of a valid id, as text for a message.
    static let idRule =
        "1 to \(AgentDefinition.idCharacterLimit) of [a-z0-9-] with no leading, trailing, or doubled hyphen"

    /// Tells if `id` is a valid agent id: 1 to 64 of `[a-z0-9-]`, with no
    /// leading, trailing, or doubled hyphen.
    ///
    /// - Parameter id: The name of the agent folder.
    /// - Returns: `true` when the id is valid.
    static func isValidID(_ id: String) -> Bool {
        (1...AgentDefinition.idCharacterLimit).contains(id.count)
            && id.allSatisfy(isIDCharacter)
            && id.first != hyphen
            && id.last != hyphen
            && !id.contains(doubledHyphen)
    }

    /// The skip for an agent folder name that is not a valid id.
    ///
    /// - Parameter id: The name of the agent folder.
    /// - Returns: The finding.
    static func invalidIDFinding(_ id: String) -> AgentFinding {
        AgentFinding(
            code: .invalidID, severity: .skip,
            message: "the folder name '\(id)' is not \(idRule); the file is skipped")
    }

    /// The warning for an agent file of the old format: a `.md` file
    /// directly in `agents/`. The file gives no agent.
    ///
    /// - Parameter name: The file name with no `.md`.
    /// - Returns: The finding. Its message names the path of the new format.
    static func oldFormatFinding(_ name: String) -> AgentFinding {
        let folder = MarketplaceLayer.agentsDirectoryName
        return AgentFinding(
            code: .oldFormat, severity: .warning,
            message: "the file '\(folder)/\(name).md' has the old agent format and does not load; "
                + "move it to '\(folder)/\(name)/\(MarketplaceLayer.agentDocumentName)'")
    }

    /// Applies each frontmatter rule.
    ///
    /// - Parameters:
    ///   - id: The name of the agent folder.
    ///   - frontmatter: The decoded frontmatter.
    ///   - checksName: Whether the `name` rule applies. The default is
    ///     `true`. With `false`, the rules are `displayNameRules`.
    /// - Returns: The findings of all the rules, in order.
    static func findings(id: String, frontmatter: AgentFrontmatter, checksName: Bool = true) -> [AgentFinding] {
        (checksName ? frontmatterRules : displayNameRules).flatMap { rule in rule(id, frontmatter) }
    }

    /// Applies the rule of the body, then each frontmatter rule. The load and
    /// the writer use this one function.
    ///
    /// - Parameters:
    ///   - id: The name of the agent folder.
    ///   - frontmatter: The decoded frontmatter.
    ///   - body: The raw body.
    ///   - layer: The layer of the file.
    ///   - checksName: Whether the `name` rule applies.
    /// - Returns: The findings of all the rules, in order.
    static func findings(
        id: String, frontmatter: AgentFrontmatter, body: String, in layer: DotfolderStack.Layer, checksName: Bool
    ) -> [AgentFinding] {
        bodyFindings(of: body, in: layer) + findings(id: id, frontmatter: frontmatter, checksName: checksName)
    }

    /// Checks the syntax of the template of a body, with no render.
    ///
    /// - Parameters:
    ///   - body: The raw body.
    ///   - layer: The layer of the file. The trust of the template comes from
    ///     it.
    /// - Returns: One `skip` with the cause when the body does not parse, else
    ///   no finding. A body that fails only at the render gives no finding.
    private static func bodyFindings(of body: String, in layer: DotfolderStack.Layer) -> [AgentFinding] {
        do {
            try AgentBodyRenderer.checkSyntax(of: body, in: layer)
            return []
        } catch {
            return [
                AgentFinding(
                    code: .failedRender, severity: .skip,
                    message: "`body` does not render, and the agent does not start: \(error)")
            ]
        }
    }

    /// Tells if `text` holds a character that is not white space.
    ///
    /// - Parameter text: The value of a key, or `nil`.
    /// - Returns: `true` when the value holds text.
    static func holdsText(_ text: String?) -> Bool {
        !(text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Tells if `character` can be in an id.
    ///
    /// - Parameter character: One character of an agent folder name.
    /// - Returns: `true` for an ASCII lowercase letter, an ASCII digit, or a
    ///   hyphen.
    private static func isIDCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLowercase || character.isNumber || character == hyphen)
    }

    /// The `name` rule: absent, or not equal to the folder name, is a
    /// warning.
    private static func nameFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        guard let name = frontmatter.name else {
            return [AgentFinding(
                code: .missingName, severity: .warning,
                message: "the frontmatter has no 'name'; the folder name '\(id)' is the id")]
        }
        guard name != id else {
            return []
        }
        return [AgentFinding(
            code: .mismatchedName, severity: .warning,
            message: "the 'name' value '\(name)' is not equal to the folder name '\(id)'; the folder name is the id")]
    }

    /// The `description` rule: absent or empty is a warning, and longer than
    /// the limit is a warning.
    private static func descriptionFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        guard holdsText(frontmatter.description) else {
            return [AgentFinding(
                code: .missingDescription, severity: .warning,
                message: "the frontmatter has no 'description'; the agent is not model-visible")]
        }
        guard (frontmatter.description?.count ?? 0) > AgentDefinition.descriptionCharacterLimit else {
            return []
        }
        return [AgentFinding(
            code: .longDescription, severity: .warning,
            message: "the 'description' is longer than \(AgentDefinition.descriptionCharacterLimit) characters")]
    }

    /// The `model` rule of this layer: a `model` key must hold text.
    private static func modelFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        guard frontmatter.model != nil, !holdsText(frontmatter.model) else {
            return []
        }
        return [AgentFinding(
            code: .emptyModel, severity: .warning, message: "the 'model' value is empty; the run uses the default slot")]
    }

    /// The tier 3 rule: each tier 3 key is an advisory.
    private static func unsupportedKeyFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        keyFindings(frontmatter.unsupportedFields, code: .unsupportedKey, reason: "is not supported; the key is ignored")
    }

    /// The unknown key rule: each unknown key is an advisory.
    private static func unknownKeyFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        keyFindings(frontmatter.unknownFields, code: .unknownKey, reason: "is not known; the key is kept as data on the listing")
    }

    /// The `enabled` rule: `false` is an advisory, because the agent is in the
    /// catalog as the file asks. A value that is not `true` or `false` is a
    /// warning, because it also turns the agent off.
    static func enabledFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        switch frontmatter.enablement {
        case .enabled: []
        case .disabled: [AgentFinding(code: .disabledAgent, severity: .advisory, message: disabledMessage)]
        case .invalid(let message): [AgentFinding(code: .invalidEnabled, severity: .warning, message: message)]
        }
    }

    /// The `background` rule: `background: false` is an advisory, because
    /// each run is a background run.
    private static func backgroundFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        guard frontmatter.background == false else {
            return []
        }
        return [AgentFinding(
            code: .ignoredBackground, severity: .advisory, message: "'background: false' is ignored; each run is a background run")]
    }

    /// The access key rule: an incorrect `disallowedTools`, `tools`, or
    /// `maxTurns` value is a warning (`AgentAccessKey`).
    private static func accessKeyFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        AgentAccessKey.incorrectKeys(in: frontmatter).map(\.finding)
    }

    /// The wrong type rule: a value of the wrong type is an advisory, when
    /// its key is not an access key.
    private static func wrongTypeFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        Array(
            frontmatter.wrongTypeKeys.lazy
                .filter { key in AgentAccessKey(rawValue: key) == nil }
                .compactMap(wrongTypeAdvisory))
    }

    /// The advisory for one key whose value has the wrong type.
    ///
    /// - Parameter key: The key as the file writes it.
    /// - Returns: The advisory, or `nil` when the key is not a tier 1 or
    ///   tier 2 field.
    private static func wrongTypeAdvisory(key: String) -> AgentFinding? {
        AgentFrontmatterField.byKey[key].map { field in
            AgentFinding(
                code: .wrongType, severity: .advisory,
                message: AgentFrontmatter.wrongTypeNote(key: key, expected: field.kind))
        }
    }

    /// The tags rule: a key `tags` that is not a list of texts, and tags under
    /// `metadata.tags`, are each an advisory `INVALID_TAGS` of the one reader
    /// of Extras. The agent loads with the tags that it has.
    private static func tagsFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        frontmatter.tagRead.diagnostics.map { message in
            AgentFinding(code: .invalidTags, severity: .advisory, message: message)
        }
    }

    /// The decode note rule: each decode note is an advisory.
    private static func noteFindings(id: String, frontmatter: AgentFrontmatter) -> [AgentFinding] {
        frontmatter.notes.map { note in AgentFinding(code: .decodeNote, severity: .advisory, message: note) }
    }

    /// One advisory for each key of `fields`, in sorted key order.
    ///
    /// - Parameters:
    ///   - fields: The keys with their values.
    ///   - code: The code of each finding.
    ///   - reason: The end of the message, after the key.
    /// - Returns: The findings.
    private static func keyFindings(
        _ fields: [String: YAMLValue], code: AgentDiagnostic.Code, reason: String
    ) -> [AgentFinding] {
        fields.keys.sorted().map { key in
            AgentFinding(code: code, severity: .advisory, message: "the key '\(key)' \(reason)")
        }
    }
}
