import FoundationModelsExtras

// The tags of the agents of a catalog and the findings of the facts file
// (`docs/SHARED-SURFACES.md` of FoundationModelsExtras, section "Tags").
// `CatalogTags` and `CatalogItemFacts` of Extras do each merge and each read;
// this extension only gives their results to the catalog.

extension AgentCatalog {
    /// Gives the effective tags of an agent: the tags of its file, then the
    /// tags of its facts entry, once by `TagKey`
    /// (`CatalogTags.effective(fileTags:facts:)`).
    ///
    /// - Parameter id: The id of the agent.
    /// - Returns: The tags, or an empty list when no agent has the id.
    public func tags(of id: String) -> [String] {
        guard let definition = definition(named: id) else {
            return []
        }
        return CatalogTags.effective(fileTags: definition.fileTags, facts: factsByID[id])
    }

    /// Gives the entry of an id in the facts file.
    ///
    /// - Parameter id: The id.
    /// - Returns: The entry, or `nil` when the facts file has none.
    func facts(of id: String) -> ItemFacts? {
        factsByID[id]
    }

    /// Gives this catalog with the facts of each agent and the findings of
    /// the facts file: `FACTS_INVALID` for a file that does not parse,
    /// `FACTS_ORPHAN` for an entry whose id names no agent, and
    /// `IGNORED_FACTS_ENABLED` for an agent of a writable layer whose entry
    /// has `enabled`: its file holds `enabled`. The call reads the facts file
    /// of the highest user layer (``CatalogFactsLocation``).
    ///
    /// The ids that the catalog knows are the ids of the agents and each id
    /// that a diagnostic names, thus an agent that did not load is not an
    /// orphan.
    ///
    /// - Parameters:
    ///   - localLayers: The local layers of the build, lowest precedence
    ///     first.
    ///   - marketplaceLayerCount: The count of the marketplace layers of the
    ///     build: the first positions of the combined layer list.
    /// - Returns: The catalog. With no user layer, this catalog.
    func readingFacts(of localLayers: [DotfolderStack.Layer], marketplaceLayerCount: Int) -> AgentCatalog {
        guard let userIndex = CatalogFactsLocation.userLayerIndex(in: localLayers),
            let facts = CatalogFactsLocation.agentFacts(in: localLayers)
        else {
            return self
        }
        let knownIDs = Set(definitions.map(\.id)).union(diagnostics.compactMap(\.agent))
        let provenance = AgentDiagnostic.Provenance(
            layerIndex: marketplaceLayerCount + userIndex, layerRoot: localLayers[userIndex].root, url: facts.fileURL)
        let writableIDs = definitions.filter(\.isWritable).map(\.id)
        let findings = facts.findings(knownIDs: knownIDs, writableIDs: writableIDs).compactMap { finding in
            AgentDiagnostic(finding, provenance: provenance)
        }
        return AgentCatalog(
            definitions: definitions, diagnostics: diagnostics + findings, conflicts: conflictsByID,
            fileDates: fileDatesByID, facts: facts.allFacts())
    }
}

extension CatalogItemFacts {
    /// Gives the findings of this facts file for one catalog: the findings of
    /// Extras (`diagnostics(knownIDs:)`: `FACTS_INVALID` and `FACTS_ORPHAN`),
    /// then `IGNORED_FACTS_ENABLED` for each writable item whose entry has
    /// `enabled`, because its file holds `enabled`. The agents and the
    /// schedules read their facts with it.
    ///
    /// - Parameters:
    ///   - knownIDs: Each id that the catalog knows, also an item that did not
    ///     load.
    ///   - writableIDs: The ids of the items whose file takes a write.
    /// - Returns: The findings, in that order.
    func findings(knownIDs: Set<String>, writableIDs: [String]) -> [CatalogDiagnostic] {
        let entries = allFacts()
        let ignored = writableIDs.filter { entries[$0]?.enabled != nil }.map(ignoredEnabledDiagnostic(of:))
        return diagnostics(knownIDs: knownIDs) + ignored
    }
}

extension AgentDefinition {
    /// Whether a write can change the file of the agent: a user layer or a
    /// project layer gave it. The file of a defaults layer or a marketplace
    /// layer takes no write, thus its tags go to the facts file.
    var isWritable: Bool {
        marketplaceLayer == nil && AgentWriteLayer.allCases.contains { $0.source == layer.source }
    }
}

extension AgentDiagnostic {
    /// Makes the diagnostic of a finding of the facts file.
    ///
    /// - Parameters:
    ///   - finding: The finding of `CatalogItemFacts`.
    ///   - provenance: The facts file and its layer.
    /// - Returns: The diagnostic, or `nil` for a code that ``Code`` does not
    ///   have.
    init?(_ finding: CatalogDiagnostic, provenance: Provenance) {
        guard let code = Code(rawValue: finding.code) else {
            return nil
        }
        self.init(
            code: code, severity: Severity(finding.severity), agent: finding.id?.text, provenance: provenance,
            message: finding.message)
    }
}

extension AgentDiagnostic.Severity {
    /// The severity of a finding of the catalog contract: `ERROR` is a skip.
    ///
    /// - Parameter severity: The severity of the catalog contract.
    init(_ severity: CatalogDiagnostic.Severity) {
        switch severity {
        case .advisory: self = .advisory
        case .warning: self = .warning
        case .error: self = .skip
        }
    }
}
