import Foundation
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Marketplace

/// One validated agent: the frontmatter of one `AGENT.md` file after the rule
/// table, the raw body, and the provenance.
///
/// The body is the system prompt, as the file writes it. This type does not
/// render the body; the run renders it at run start.
public struct AgentDefinition: Sendable {
    /// The maximum count of characters in an id: the limit of the catalog
    /// name rule of the registry (`CatalogName.maxCharacters`).
    static let idCharacterLimit = CatalogName.maxCharacters

    /// The count of characters in a `description` above which the file gets
    /// a warning.
    static let descriptionCharacterLimit = 1024

    /// The id of the agent: the name of its folder, or
    /// ``AgentCatalog/defaultAgentID`` for the root `AGENT.md` of a local
    /// layer.
    public let id: String

    /// The `name` key, or `nil` when the key is absent or holds no text.
    ///
    /// For an agent folder, the rule table requires the key to be equal to
    /// the id. The root `AGENT.md` of a local layer has a display name here,
    /// for example `Default`. ``displayName`` gives the name to show.
    public let name: String?

    /// The name to show for the agent: the ``name`` key, or the ``id`` when
    /// the file has no `name` key.
    public var displayName: String {
        name ?? id
    }

    /// The `description` key. It tells the model when to use the agent.
    public let description: String?

    /// The body of the file, raw and not rendered.
    public let body: String

    /// The `model` key, as text, or `nil` when the key is absent or empty.
    /// The runner matches it to a slot.
    public let model: String?

    /// The fold prompt of this agent, or `nil` for
    /// `CompactionPrompt.default`.
    public let compactionPrompt: CompactionPrompt?

    /// The maximum count of passes through the tool loop, or `nil` for no
    /// limit of the agent. A `maxTurns` value that is not a whole number
    /// greater than 0 gives a limit of 1 pass.
    public let maxTurns: Int?

    /// The `tools` entries, or `nil` when the key is absent. A `tools` value
    /// that is not a list of text gives only its text entries. A
    /// `disallowedTools` value that is not a list of text gives an empty
    /// list, because the deny cannot be read in full.
    public let tools: [String]?

    /// The `disallowedTools` entries. Empty when the key is absent.
    public let disallowedTools: [String]

    /// The skills to load into the instructions of a run. Empty when the key
    /// is absent.
    public let skills: [String]

    /// The `color` key (tier 2, data only).
    public let color: String?

    /// The `background` key (tier 2, data only).
    public let background: Bool?

    /// The keys that this package does not know, with their values.
    public let unknownFields: [String: YAMLValue]

    /// The tags of the file: the top-level key `tags`, then an old nested
    /// `metadata.tags`, once by `TagKey`. ``AgentCatalog/tags(of:)`` adds the
    /// tags of the facts file.
    public let fileTags: [String]

    /// `true` when the agent is on. `false` when the `enabled` key is `false`,
    /// or is not `true` or `false`.
    ///
    /// An agent that is off stays in the catalog. It is not model-visible and
    /// not a slash command, and no run of it can start.
    public let isEnabled: Bool

    /// `true` when `list agents` shows the agent while it is off: the agent is
    /// off, `disable-model-invocation` is not `true`, and the agent is not the
    /// default agent. The description can be absent: a nearer `AGENT.md` with
    /// only `enabled: false` turns off the agent of a farther layer.
    let isListedAsDisabled: Bool

    /// `true` when the model can see and start the agent: the agent is on, the
    /// description is valid, `disable-model-invocation` is not `true`, and the
    /// agent is not the default agent.
    ///
    /// The default agent (``AgentCatalog/defaultAgentID``) is the main
    /// session of the host, thus it is never model-visible, whatever its
    /// frontmatter says. Otherwise the main session could give its task to a
    /// copy of itself.
    public let isModelVisible: Bool

    /// `true` when the agent is a slash command: the agent is on,
    /// `user-invocable` is not `false`, and the agent is not the default agent.
    public let isUserInvocable: Bool

    /// The decoded frontmatter. The search gets its keys and values
    /// (``AgentSearchEntry``).
    let frontmatter: AgentFrontmatter

    /// The layer that gave the file.
    public let layer: DotfolderStack.Layer

    /// The file of the agent: the layer position, the layer root, the URL,
    /// and the marketplace.
    public let provenance: AgentDiagnostic.Provenance

    /// The marketplace layer that gave the file, or `nil` for a local layer.
    ///
    /// The render of the body uses it for the partial scope: a marketplace
    /// document sees its own marketplace and the local layers.
    public let marketplaceLayer: MarketplaceLayer?

    /// Where the document sits in its layer. The render of the body reads it
    /// for the path of the document and for the partial scope.
    let kind: AgentDocumentKind

    /// The URL of the agent document: `<layer root>/agents/<id>/AGENT.md`,
    /// or, for the agent folder form of a local layer,
    /// `<layer root>/<id>/AGENT.md` or `<layer root>/AGENT.md`.
    public var url: URL {
        provenance.url
    }

    /// The URL of the agent folder of the winning layer:
    /// `<layer root>/agents/<id>/`, or, for the agent folder form,
    /// `<layer root>/<id>/`. The folder of the default agent of the root
    /// `AGENT.md` is the layer root itself.
    ///
    /// The folder holds `AGENT.md` and the resources of the agent: each other
    /// file of the folder. The resources of the default agent are the files
    /// of the layer root other than `AGENT.md`, `_partials/`, and the agent
    /// folders. A copy of the folder in a lower layer is hidden, thus this
    /// URL names the folder of the layer that gave the document.
    public var folderURL: URL {
        provenance.url.deletingLastPathComponent()
    }

    /// The marketplace of the layer, or `nil` for a local layer.
    public var marketplace: MarketplaceProvenance? {
        provenance.marketplace
    }

    /// The listing of this agent.
    public var listing: AgentListing {
        AgentListing(definition: self)
    }

    /// Makes a definition from one located document, and applies the rule
    /// table.
    ///
    /// A folder name that is not a valid id, a missing document, and a
    /// frontmatter that did not decode each give one `skip` and `nil`. A
    /// body whose template does not parse gives one `skip`, and the agent stays
    /// in the catalog. Each other rule adds a `warning` or an `advisory`, and
    /// the agent loads. An
    /// agent that is off gets only the finding of its `enabled` key.
    ///
    /// - Parameters:
    ///   - id: The name of the agent folder.
    ///   - document: The winning copy of the file, or `nil`.
    ///   - provenance: The file of the agent. The caller makes it from the
    ///     same located document. For a marketplace file, its
    ///     `marketplace` is the provenance of `marketplaceLayer`.
    ///   - marketplaceLayer: The marketplace layer that gave the file. The
    ///     default is `nil`, a local layer.
    ///   - diagnostics: The list that receives the diagnostics of the file.
    public init?(
        id: String,
        document: Located<FrontmatterDocument<AgentFrontmatter>>?,
        provenance: AgentDiagnostic.Provenance,
        marketplaceLayer: MarketplaceLayer? = nil,
        diagnostics: inout [AgentDiagnostic]
    ) {
        self.init(
            id: id, document: document, provenance: provenance, marketplaceLayer: marketplaceLayer,
            kind: .agentsFolder, diagnostics: &diagnostics)
    }

    /// Makes a definition from one located document of a known kind, and
    /// applies the rule table.
    ///
    /// The rules are those of `init(id:document:provenance:marketplaceLayer:diagnostics:)`.
    /// The one difference is the `name` rule: the root document of a local
    /// layer has a display name, thus the rule table does not
    /// check its `name`.
    ///
    /// - Parameters:
    ///   - id: The name of the agent folder, or `default` for the root
    ///     document of a local layer.
    ///   - document: The winning copy of the file, or `nil`.
    ///   - provenance: The file of the agent.
    ///   - marketplaceLayer: The marketplace layer that gave the file, or
    ///     `nil` for a local layer.
    ///   - kind: Where the document sits in its layer.
    ///   - diagnostics: The list that receives the diagnostics of the file.
    init?(
        id: String,
        document: Located<FrontmatterDocument<AgentFrontmatter>>?,
        provenance: AgentDiagnostic.Provenance,
        marketplaceLayer: MarketplaceLayer?,
        kind: AgentDocumentKind,
        diagnostics: inout [AgentDiagnostic]
    ) {
        guard AgentDefinitionRules.isValidID(id) else {
            diagnostics.append(
                AgentDefinitionRules.invalidIDFinding(id).diagnostic(agent: nil, provenance: provenance))
            return nil
        }
        guard let document, let frontmatter = document.value.metadata else {
            diagnostics.append(
                AgentDefinitionRules.noFrontmatterFinding.diagnostic(agent: id, provenance: provenance))
            return nil
        }
        let findings =
            frontmatter.enablement.isEnabled
            ? AgentDefinitionRules.findings(
                id: id, frontmatter: frontmatter, body: document.value.content, in: document.layer,
                checksName: kind.checksName)
            : AgentDefinitionRules.enabledFindings(id: id, frontmatter: frontmatter)
        diagnostics += findings.map { finding in
            finding.diagnostic(agent: id, provenance: provenance)
        }
        self.init(
            id: id, frontmatter: frontmatter, body: document.value.content, layer: document.layer,
            provenance: provenance, marketplaceLayer: marketplaceLayer, kind: kind)
    }

    /// Makes a definition from a frontmatter that passed the skip rules.
    ///
    /// - Parameters:
    ///   - id: The name of the agent folder.
    ///   - frontmatter: The decoded frontmatter.
    ///   - body: The raw body of the file.
    ///   - layer: The layer that gave the file.
    ///   - provenance: The file of the agent.
    ///   - marketplaceLayer: The marketplace layer that gave the file, or
    ///     `nil` for a local layer.
    ///   - kind: Where the document sits in its layer.
    private init(
        id: String,
        frontmatter: AgentFrontmatter,
        body: String,
        layer: DotfolderStack.Layer,
        provenance: AgentDiagnostic.Provenance,
        marketplaceLayer: MarketplaceLayer?,
        kind: AgentDocumentKind
    ) {
        let hasValidDescription = AgentDefinitionRules.holdsText(frontmatter.description)
        let incorrectKeys = AgentAccessKey.incorrectKeys(in: frontmatter)
        self.id = id
        self.name = AgentDefinitionRules.holdsText(frontmatter.name) ? frontmatter.name : nil
        self.description = frontmatter.description
        self.body = body
        self.model = AgentDefinitionRules.holdsText(frontmatter.model) ? frontmatter.model : nil
        self.compactionPrompt = frontmatter.compactionPrompt.map { text in
            CompactionPrompt(name: "agent/\(id)", text: text)
        }
        self.maxTurns =
            incorrectKeys.contains(.maxTurns) ? AgentAccessKey.failClosedTurnLimit : frontmatter.maxTurns
        self.tools = Self.tools(of: frontmatter, incorrectKeys: incorrectKeys)
        self.disallowedTools = frontmatter.disallowedTools ?? []
        self.skills = frontmatter.skills ?? []
        self.color = frontmatter.color
        self.background = frontmatter.background
        self.unknownFields = frontmatter.unknownFields
        self.fileTags = frontmatter.fileTags
        let isDefaultAgent = id == AgentCatalog.defaultAgentID
        let isEnabled = frontmatter.enablement.isEnabled
        let permitsModel = frontmatter.disableModelInvocation != true && !isDefaultAgent
        self.isEnabled = isEnabled
        self.isListedAsDisabled = !isEnabled && permitsModel
        self.isModelVisible = isEnabled && hasValidDescription && permitsModel
        self.isUserInvocable = isEnabled && frontmatter.userInvocable != false && !isDefaultAgent
        self.frontmatter = frontmatter
        self.layer = layer
        self.provenance = provenance
        self.marketplaceLayer = marketplaceLayer
        self.kind = kind
    }

    /// Gives the `tools` entries that the agent gets, with the access key
    /// rule: an incorrect value gives less access.
    ///
    /// - Parameters:
    ///   - frontmatter: The decoded frontmatter.
    ///   - incorrectKeys: The access keys whose value is not correct.
    /// - Returns: No entries when the deny cannot be read in full. Only the
    ///   text entries when the `tools` value is not a list of text. Else the
    ///   `tools` value, or `nil` when the key is absent.
    private static func tools(of frontmatter: AgentFrontmatter, incorrectKeys: [AgentAccessKey]) -> [String]? {
        guard !incorrectKeys.contains(.disallowedTools) else {
            return []
        }
        return incorrectKeys.contains(.tools) ? frontmatter.tools ?? [] : frontmatter.tools
    }
}

// MARK: - A copy in the Trash

extension AgentDefinition {
    /// The position of the one layer of the stack of a copy in the Trash.
    private static let trashLayerIndex = 0

    /// Makes the definition of an agent copy in the Trash, from its
    /// `AGENT.md` as it is in the Trash, with no rule table: a list of the
    /// Trash shows each copy, also a copy whose file does not load, thus it
    /// can be restored or deleted.
    ///
    /// `FrontmatterDocumentStack` of Extras reads the file, over a stack of one
    /// layer: the renamed agent folder in the Trash.
    ///
    /// - Parameter copy: The copy in the Trash.
    init(trashed copy: TrashedCopy) {
        let layer = DotfolderStack.Layer(source: copy.layer.source, root: copy.url)
        let document = FrontmatterDocumentStack(base: DotfolderStack(layers: [layer]), decode: AgentFrontmatter.decode)
            .item(at: MarketplaceLayer.agentDocumentName)
        self.init(
            id: copy.id, frontmatter: document?.value.metadata ?? AgentFrontmatter(),
            body: document?.value.content ?? "", layer: layer,
            provenance: AgentDiagnostic.Provenance(
                layerIndex: Self.trashLayerIndex, layerRoot: copy.url,
                url: copy.url.appending(path: MarketplaceLayer.agentDocumentName, directoryHint: .notDirectory)),
            marketplaceLayer: nil, kind: .agentFolder)
    }
}
