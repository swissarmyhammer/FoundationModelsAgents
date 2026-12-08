import Foundation
import FoundationModelsExtras
import Marketplace

// The types of the `agents` GraphQL endpoint (AG-8): the enums, and the
// objects that the resolvers give. Each object is a value made from one
// catalog of the registry, thus a response reads one catalog.
//
// Each id is a `ToolkitID`, the `ID` scalar of the toolkit
// (`addToolkitIDScalar()`): a String in the output, and a String or an Int in
// the input.

// MARK: - The layer

extension CatalogLayer.Name {
    /// The kinds of a layer of the agents, in the order of the
    /// `AgentLayerName` enum.
    static let ofAgents: [CatalogLayer.Name] = [.defaults, .user, .project, .marketplace]

    /// Gives the name of a source of the layer stack.
    ///
    /// - Parameter source: The source of the layer.
    init(_ source: DotfolderStack.Source) {
        switch source {
        case .defaults:
            self = .defaults
        case .user:
            self = .user
        case .project:
            self = .project
        case .marketplace:
            self = .marketplace
        }
    }
}

extension CatalogLayer {
    /// Makes the `AgentLayer` object of a layer of the stack.
    ///
    /// - Parameter layer: The layer.
    init(_ layer: DotfolderStack.Layer) {
        self.init(name: Name(layer.source), root: layer.root.path)
    }
}

extension AgentWriteLayer {
    /// The name of the layer in the catalog contract.
    var catalogName: CatalogLayer.Name {
        CatalogLayer.Name(source)
    }

    /// Gives the write layer of a name of the catalog contract.
    ///
    /// - Parameter name: The name. A read-only layer gives `nil`.
    init?(_ name: CatalogLayer.Name) {
        guard let layer = Self.allCases.first(where: { $0.catalogName == name }) else { return nil }
        self = layer
    }
}

// MARK: - Objects

/// The `AgentMarketplace` object: the marketplace that gave an agent.
///
/// The object has no URL of the source: a URL can hold a credential, and the
/// endpoint never gives one.
struct AgentsGraphMarketplace: Codable, Equatable, Sendable {
    /// The display id of the marketplace.
    let id: ToolkitID

    /// The commit of the snapshot, or `nil` before the first install.
    let sha: String?

    /// Makes the object of the provenance of a marketplace.
    ///
    /// - Parameter provenance: The provenance.
    init(_ provenance: MarketplaceProvenance) {
        id = ToolkitID(provenance.id)
        sha = provenance.sha
    }
}

extension CatalogDiagnostic.Severity {
    /// Gives the severity of the catalog contract (D251) of a diagnostic of
    /// the agents: `ERROR` for a ``AgentDiagnostic/Severity/skip``, because
    /// the agent does not load or does not start. The endpoint and the `agents` tool name a
    /// severity with this value.
    ///
    /// - Parameter severity: The severity of the diagnostic.
    init(_ severity: AgentDiagnostic.Severity) {
        switch severity {
        case .advisory:
            self = .advisory
        case .warning:
            self = .warning
        case .skip:
            self = .error
        }
    }
}

extension CatalogDiagnostic {
    /// Makes the shared `Diagnostic` object of a diagnostic of the agents.
    ///
    /// The `id` is the id of the agent, or `nil` when the folder name is not
    /// a valid id. The `path` is the absolute path of the file of the finding.
    ///
    /// - Parameter diagnostic: The diagnostic.
    init(_ diagnostic: AgentDiagnostic) {
        self.init(
            code: diagnostic.code.rawValue, severity: Severity(diagnostic.severity),
            id: diagnostic.agent.map(ToolkitID.init(_:)), path: diagnostic.provenance.url.path,
            message: diagnostic.message)
    }

    /// Gives the objects of the diagnostics of a catalog that name one agent
    /// id.
    ///
    /// - Parameters:
    ///   - id: The agent id.
    ///   - catalog: The catalog.
    /// - Returns: The objects, in the order of the catalog.
    static func naming(_ id: String, in catalog: AgentCatalog) -> [CatalogDiagnostic] {
        catalog.diagnostics.filter { $0.agent == id }.map(CatalogDiagnostic.init(_:))
    }
}

/// The `AgentConflict` object: one unresolved conflict version of the file
/// of an agent, for example a version of a sync service from a different
/// device.
struct AgentsGraphConflict: Codable, Equatable, Sendable {
    /// The id of the version, ``AgentConflictVersion/id``.
    let id: ToolkitID

    /// The name of the device that saved the version, or `nil`.
    let deviceName: String?

    /// The time of the last change of the version, or `nil`.
    let modifiedAt: DateTime?

    /// Makes the object of a conflict version.
    ///
    /// - Parameter version: The version.
    init(_ version: AgentConflictVersion) {
        id = ToolkitID(version.id)
        deviceName = version.deviceName
        modifiedAt = version.modificationDate.map(DateTime.init)
    }
}

/// The `Agent` object: one agent of the catalog.
struct AgentsGraphAgent: Equatable, Sendable {
    /// The canonical id of the agent, ``AgentDefinition/id``.
    let id: ToolkitID

    /// The name to show, ``AgentDefinition/displayName``: the `name` key, or
    /// the id when the key is absent.
    let name: String

    /// The absolute path of the `AGENT.md` of the agent, in the layer that
    /// gave it: ``AgentDefinition/url``.
    let path: String

    /// The `description` key, or `nil` when the key is absent.
    let description: String?

    /// The `model` key, or `nil` when the key is absent or empty.
    let model: String?

    /// The `color` key, or `nil` when the key is absent.
    let color: String?

    /// The `background` key, or `nil` when the key is absent.
    let background: Bool?

    /// The Markdown body of the `AGENT.md`, not rendered.
    let body: String

    /// `true` when the agent is on, ``AgentDefinition/isEnabled``.
    let enabled: Bool

    /// `true` when the model can see and start the agent.
    let isModelVisible: Bool

    /// `true` when the agent is a slash command.
    let isUserInvocable: Bool

    /// `true` for the default agent, ``AgentCatalog/defaultAgentID``.
    let isDefault: Bool

    /// The layer that gave the agent.
    let layer: CatalogLayer

    /// The marketplace that gave the agent, or `nil` for a local layer.
    let marketplace: AgentsGraphMarketplace?

    /// The id of ``marketplace``, or `nil` for a local layer.
    let marketplaceId: ToolkitID?

    /// Each diagnostic of the catalog that names the agent, in the order of
    /// the catalog.
    let diagnostics: [CatalogDiagnostic]

    /// Each unresolved conflict version of the file of the agent, in the
    /// order of the source.
    let conflicts: [AgentsGraphConflict]

    /// The tags of the agent. For a live agent, its effective tags
    /// (``AgentCatalog/tags(of:)``): the tags of its file, then the tags of
    /// its facts entry. For a copy in the Trash, the tags of its file in the
    /// Trash: the facts entry of the id belongs to the live agent of the id.
    let tags: [String]

    /// The trash id of a copy in the Trash, or `nil` for a live agent.
    var trashID: ToolkitID?

    /// The time of the trash of a copy in the Trash, in ISO 8601 and UTC, or
    /// `nil` for a live agent.
    var trashedAt: String?

    /// The box of ``uncovered``.
    private var uncoveredBox: AgentsGraphBox<AgentsGraphAgent>?

    /// The live agent of the same id that the trash of this copy uncovered in
    /// a lower layer, or `nil` for a live agent and when no such copy
    /// applies.
    var uncovered: AgentsGraphAgent? {
        uncoveredBox?.item
    }

    /// Makes the object of one agent of a catalog.
    ///
    /// - Parameters:
    ///   - definition: The agent.
    ///   - catalog: The catalog that holds the agent. It gives the
    ///     diagnostics, the conflict versions and the tags of the agent.
    init(_ definition: AgentDefinition, in catalog: AgentCatalog) {
        id = ToolkitID(definition.id)
        name = definition.displayName
        path = definition.url.path
        description = definition.description
        model = definition.model
        color = definition.color
        background = definition.background
        body = definition.body
        enabled = definition.isEnabled
        isModelVisible = definition.isModelVisible
        isUserInvocable = definition.isUserInvocable
        isDefault = definition.id == AgentCatalog.defaultAgentID
        layer = CatalogLayer(definition.layer)
        marketplace = definition.marketplace.map(AgentsGraphMarketplace.init)
        marketplaceId = marketplace?.id
        diagnostics = CatalogDiagnostic.naming(definition.id, in: catalog)
        conflicts = catalog.conflicts(of: definition.id).map(AgentsGraphConflict.init)
        tags = catalog.tags(of: definition.id)
    }

    /// Makes the object of an agent copy in the Trash, from its file in the
    /// Trash as it is.
    ///
    /// - Parameters:
    ///   - copy: The copy in the Trash.
    ///   - uncovered: The live agent of the same id that the trash uncovered
    ///     in a lower layer, or `nil`.
    init(trashed copy: TrashedCopy, uncovered: AgentsGraphAgent?) {
        let definition = AgentDefinition(trashed: copy)
        id = ToolkitID(copy.id)
        name = definition.displayName
        path = definition.url.path
        description = definition.description
        model = definition.model
        color = definition.color
        background = definition.background
        body = definition.body
        enabled = definition.isEnabled
        isModelVisible = false
        isUserInvocable = false
        isDefault = false
        layer = CatalogLayer(name: CatalogLayer.Name(copy.layer.source), root: copy.layerRoot.path)
        marketplace = nil
        marketplaceId = nil
        diagnostics = []
        conflicts = []
        tags = definition.fileTags
        trashID = ToolkitID(copy.trashID)
        trashedAt = copy.trashedAt.formatted(.iso8601)
        uncoveredBox = uncovered.map(AgentsGraphBox.init)
    }
}

/// The box of the `uncovered` item of a copy in the Trash: an agent of the
/// `agents` endpoint, or a schedule of the `schedules` endpoint. A struct
/// cannot hold a value of its own type, thus the field holds this box.
final class AgentsGraphBox<Item: Equatable & Sendable>: Equatable, Sendable {
    /// The item in the box.
    let item: Item

    /// Puts an item in a box.
    ///
    /// - Parameter item: The item.
    init(_ item: Item) {
        self.item = item
    }

    /// Tells if two boxes hold the same item.
    ///
    /// - Parameters:
    ///   - lhs: A box.
    ///   - rhs: Another box.
    /// - Returns: `true` when the items are equal.
    static func == (lhs: AgentsGraphBox, rhs: AgentsGraphBox) -> Bool {
        lhs.item == rhs.item
    }
}

// MARK: - Arguments

/// The arguments of `Query.agent`.
struct AgentsGraphAgentArguments: Codable, Sendable {
    /// The id of the agent, as `start agent` takes it: the exact canonical
    /// id. An Int input names the id of its decimal text.
    let id: ToolkitID
}

/// The arguments of `Subscription.changes`.
struct AgentsGraphChangesArguments: Codable, Sendable {
    /// The cursor to resume after, or `nil` for the changes after the start
    /// of the subscription only.
    let after: String?
}

/// The arguments of `Query.agents`: the page, and the filter.
struct AgentsGraphAgentsArguments: Codable, Sendable {
    /// The most agents of the page, or `nil` for `ListPaging.defaultSize`.
    let first: Int?

    /// The cursor of the page before, or `nil` for the first page.
    let after: String?

    /// The query that each agent of the page must pass, or `nil` for each
    /// agent.
    let filter: String?
}
