import FoundationModelsExtras

/// One generation of the schedule catalog: every schedule that loaded, and
/// every diagnostic of the read.
///
/// A catalog is a value. ``AgentRegistry/scheduleCatalog()`` gives the
/// value of the last build, and `AgentRegistry.load()` or
/// `AgentRegistry.reload()` swaps in a new one. A catalog that a caller
/// holds does not change.
public struct ScheduleCatalog: Sendable {
    /// The catalog with no schedule and no diagnostic: the catalog before the
    /// first build.
    static let empty = ScheduleCatalog(definitions: [], diagnostics: [])

    /// Each schedule that loaded, sorted by id. A schedule that its
    /// `enabled` key turns off is here too, with
    /// ``ScheduleDefinition/isEnabled`` `false`.
    public let definitions: [ScheduleDefinition]

    /// Each diagnostic of the read, in the id order of the schedule folders.
    /// The diagnostics of one folder keep the order of the read.
    public let diagnostics: [ScheduleDiagnostic]

    /// Each schedule that loaded, by id.
    private let definitionsByID: [String: ScheduleDefinition]

    /// The entry of each id in the facts file of the schedules, by id.
    private let factsByID: [String: ItemFacts]

    /// Makes a catalog.
    ///
    /// - Parameters:
    ///   - definitions: Each schedule that loaded. Each id occurs one time.
    ///   - diagnostics: Each diagnostic of the read, in order.
    ///   - facts: The entry of each id in the facts file. The default has
    ///     none.
    init(definitions: [ScheduleDefinition], diagnostics: [ScheduleDiagnostic], facts: [String: ItemFacts] = [:]) {
        self.definitions = definitions.sorted { $0.id < $1.id }
        self.diagnostics = diagnostics
        self.definitionsByID = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
        self.factsByID = facts
    }

    /// Finds the schedule with the id `id`.
    ///
    /// - Parameter id: The id of the schedule: the name of its folder.
    /// - Returns: The schedule, or `nil` when no schedule of this catalog
    ///   has the id.
    public func definition(named id: String) -> ScheduleDefinition? {
        definitionsByID[id]
    }

    /// Gives the effective tags of a schedule: the tags of its file, then
    /// the tags of its facts entry, once by `TagKey`
    /// (`CatalogTags.effective(fileTags:facts:)`, rule d of the tags design of
    /// FoundationModelsExtras).
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The tags, or an empty list when no schedule has the id.
    public func tags(of id: String) -> [String] {
        guard let definition = definition(named: id) else {
            return []
        }
        return CatalogTags.effective(fileTags: definition.tags, facts: factsByID[id])
    }

    /// Gives this catalog with the facts of each schedule and the findings of
    /// the facts file `schedules.facts.yaml` of the highest user layer
    /// (``CatalogFactsLocation``): `FACTS_INVALID` for a file that does not
    /// parse, `FACTS_ORPHAN` for an entry whose id names no schedule, and
    /// `IGNORED_FACTS_ENABLED` for an entry with `enabled`, because each
    /// schedule is in a writable layer and its file holds `enabled`.
    ///
    /// The ids that the catalog knows are the ids of the schedules and each id
    /// that a diagnostic names, thus a schedule that did not load is not an
    /// orphan.
    ///
    /// - Parameter localLayers: The local layers of the build, lowest
    ///   precedence first.
    /// - Returns: The catalog. With no user layer, this catalog.
    func readingFacts(of localLayers: [DotfolderStack.Layer]) -> ScheduleCatalog {
        guard let userIndex = CatalogFactsLocation.userLayerIndex(in: localLayers),
            let facts = CatalogFactsLocation.scheduleFacts(in: localLayers)
        else {
            return self
        }
        let ids = definitions.map(\.id)
        let knownIDs = Set(ids).union(diagnostics.compactMap(\.schedule))
        let provenance = ScheduleDiagnostic.Provenance(
            layerIndex: userIndex, layerRoot: localLayers[userIndex].root, url: facts.fileURL)
        let findings = facts.findings(knownIDs: knownIDs, writableIDs: ids).compactMap { finding in
            ScheduleDiagnostic(finding, provenance: provenance)
        }
        return ScheduleCatalog(definitions: definitions, diagnostics: diagnostics + findings, facts: facts.allFacts())
    }
}
