import FoundationModelsExtras

/// Where the facts file of a noun of this package is: in the root of the
/// highest user layer of the local layers, beside the noun folder
/// (`docs/SHARED-SURFACES.md` of FoundationModelsExtras, section "Tags",
/// rule a). `CatalogItemFacts` of Extras names, reads and edits the file;
/// this type only finds the layer.
///
/// The agents keep `agents.facts.yaml` and the schedules keep
/// `schedules.facts.yaml`. A read-only item, which only a `defaults` or a
/// marketplace layer holds, keeps its tags there, because its own file takes
/// no write.
enum CatalogFactsLocation {
    /// The position of the highest user layer in the local layers.
    ///
    /// - Parameter localLayers: The local layers, lowest precedence first.
    /// - Returns: The position, or `nil` when no local layer is a user layer.
    static func userLayerIndex(in localLayers: [DotfolderStack.Layer]) -> Int? {
        localLayers.lastIndex { $0.source == AgentWriteLayer.user.source }
    }

    /// The facts file of a noun (`CatalogItemFacts.init(layerRoot:nouns:)`).
    ///
    /// - Parameters:
    ///   - nouns: The noun in the plural, for example `agents`.
    ///   - localLayers: The local layers, lowest precedence first.
    /// - Returns: The facts file, or `nil` when no local layer is a user
    ///   layer: then there are no facts.
    static func facts(nouns: String, in localLayers: [DotfolderStack.Layer]) -> CatalogItemFacts? {
        userLayerIndex(in: localLayers).map { index in
            CatalogItemFacts(layerRoot: localLayers[index].root, nouns: nouns)
        }
    }

    /// The facts file of the agents: `agents.facts.yaml`.
    ///
    /// - Parameter localLayers: The local layers, lowest precedence first.
    /// - Returns: The facts file, or `nil` when no local layer is a user
    ///   layer.
    static func agentFacts(in localLayers: [DotfolderStack.Layer]) -> CatalogItemFacts? {
        facts(nouns: AgentsAliases.agent.plural, in: localLayers)
    }

    /// The facts file of the schedules: `schedules.facts.yaml`.
    ///
    /// - Parameter localLayers: The local layers, lowest precedence first.
    /// - Returns: The facts file, or `nil` when no local layer is a user
    ///   layer.
    static func scheduleFacts(in localLayers: [DotfolderStack.Layer]) -> CatalogItemFacts? {
        facts(nouns: SchedulesAliases.schedule.plural, in: localLayers)
    }
}
