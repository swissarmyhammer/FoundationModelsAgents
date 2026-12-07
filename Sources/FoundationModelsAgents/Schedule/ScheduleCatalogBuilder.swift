import Foundation
import FoundationModelsExtras

/// Builds one `ScheduleCatalog` from the local layers.
///
/// `ScheduleLayerScan` finds the copies of each layer. The coordinated read
/// of `FileCoordination` reads the document of the winning copy of each id,
/// and `FrontmatterDocumentStack` splits it. `ScheduleFrontmatter.decode`
/// decodes the frontmatter, and `ScheduleDefinition.init` applies the rules.
enum ScheduleCatalogBuilder {
    /// The text of the skip for a placeholder of a schedule document.
    static let notLocalMessage =
        "the schedule document is not local yet; the next build loads it when the file is local"

    /// The result of the read of one schedule id.
    private struct ScheduleLoad {
        /// The schedule, or `nil` when the document was skipped.
        let definition: ScheduleDefinition?

        /// The diagnostics of the id, in order.
        let diagnostics: [ScheduleDiagnostic]
    }

    /// Builds the catalog of the local layers.
    ///
    /// Each `<root>/schedules/<id>/SCHEDULE.md` of the user layer and of each
    /// project layer is one schedule. A `defaults` layer gives none. The
    /// folder name is the id. The highest layer that holds a copy of an id
    /// wins it, and each lower copy gives one advisory on the diagnostics of
    /// the winner: the precedence of the agents. A bad schedule does not stop
    /// a good schedule next to it.
    ///
    /// - Parameter localLayers: The local layers, lowest precedence first.
    /// - Returns: The catalog.
    static func build(localLayers: [DotfolderStack.Layer]) -> ScheduleCatalog {
        let copies = localLayers.indices.flatMap { index in ScheduleLayerScan(localLayers[index], at: index).copies }
        let copiesByID = Dictionary(grouping: copies, by: \.id)
        let loads = copiesByID.keys.sorted().compactMap { id in
            copiesByID[id].flatMap { copies in load(copies.sorted { $0.layerIndex < $1.layerIndex }, of: localLayers) }
        }
        return ScheduleCatalog(
            definitions: loads.compactMap(\.definition), diagnostics: loads.flatMap(\.diagnostics))
    }

    /// Reads the winning copy of one id, and gives one advisory for each copy
    /// that it hides.
    ///
    /// - Parameters:
    ///   - copies: The copies of the id, lowest layer first.
    ///   - layers: The local layers of the build.
    /// - Returns: The read, or `nil` when there is no copy.
    private static func load(_ copies: [ScheduleCopy], of layers: [DotfolderStack.Layer]) -> ScheduleLoad? {
        guard let winner = copies.last else {
            return nil
        }
        let provenance = provenance(of: winner, in: layers)
        let schedule = AgentDefinitionRules.isValidID(winner.id) ? winner.id : nil
        let read = readWinner(winner, of: layers[winner.layerIndex], provenance: provenance)
        let hiddenCopyAdvisories = copies.dropLast().map { copy in
            ScheduleDiagnostic(
                code: .hiddenCopy, severity: .advisory, schedule: schedule, provenance: provenance,
                message: AgentCatalogBuilder.hiddenCopyMessage(
                    url: Self.provenance(of: copy, in: layers).url, layerIndex: copy.layerIndex))
        }
        return ScheduleLoad(definition: read.definition, diagnostics: read.diagnostics + hiddenCopyAdvisories)
    }

    /// Gives the provenance of the file of a copy.
    ///
    /// - Parameters:
    ///   - copy: The copy.
    ///   - layers: The local layers of the build.
    /// - Returns: The provenance: the layer position, the layer root, and the
    ///   URL of the file.
    private static func provenance(
        of copy: ScheduleCopy, in layers: [DotfolderStack.Layer]
    ) -> ScheduleDiagnostic.Provenance {
        let root = layers[copy.layerIndex].root
        return ScheduleDiagnostic.Provenance(
            layerIndex: copy.layerIndex, layerRoot: root, url: root.appendingPathComponent(copy.path))
    }

    /// Reads the winning copy of one schedule, and applies the rules.
    ///
    /// A placeholder gives one `skip` with `notLocalMessage`. A sync engine
    /// then downloads the file, and the next build loads it. A coordinated
    /// read that fails gives one `skip` that states the cause. A frontmatter
    /// that does not decode gives one `advisory` with the reason of the
    /// document stack, before the skip of the rules.
    ///
    /// - Parameters:
    ///   - winner: The winning copy.
    ///   - layer: The layer of the winning copy.
    ///   - provenance: The file of the schedule.
    /// - Returns: The schedule, or `nil`, with the diagnostics of the read
    ///   and of the rules.
    private static func readWinner(
        _ winner: ScheduleCopy, of layer: DotfolderStack.Layer, provenance: ScheduleDiagnostic.Provenance
    ) -> ScheduleLoad {
        let schedule = AgentDefinitionRules.isValidID(winner.id) ? winner.id : nil
        guard winner.state == .document else {
            return skip(ScheduleFinding(code: .notLocal, severity: .skip, message: notLocalMessage), schedule, provenance)
        }
        let decodeFailures = DecodeFailureLog()
        let documents = FrontmatterDocumentStack(
            base: DotfolderStack(layers: [layer]), decode: ScheduleFrontmatter.decode,
            onDiagnostic: decodeFailures.record)
        switch FileCoordination.run(.reading([]), at: provenance.url, { _ in documents.item(at: winner.path) }) {
        case .failure(let failure):
            let message = "the coordinated read of the schedule document failed: \(failure.reason)"
            return skip(ScheduleFinding(code: .failedRead, severity: .skip, message: message), schedule, provenance)
        case .success(let document):
            // As for an agent: the one failure of a document that is off is
            // its `enabled` value, and the rules give the finding of that value.
            let failures = document?.value.isEnabled == false ? [] : decodeFailures.removeAll()
            var diagnostics = failures.map { failure in
                ScheduleFinding(code: .decodeFailure, severity: .advisory, message: failure.message)
                    .diagnostic(schedule: schedule, provenance: provenance)
            }
            let definition = ScheduleDefinition(
                id: winner.id, document: document, layer: winner.layer, provenance: provenance,
                diagnostics: &diagnostics)
            return ScheduleLoad(definition: definition, diagnostics: diagnostics)
        }
    }

    /// Gives the read of a schedule that the build skips.
    ///
    /// - Parameters:
    ///   - finding: The reason for the skip.
    ///   - schedule: The id of the schedule, or `nil` when the id is not
    ///     valid.
    ///   - provenance: The file of the schedule.
    /// - Returns: No schedule, and the one diagnostic of `finding`.
    private static func skip(
        _ finding: ScheduleFinding, _ schedule: String?, _ provenance: ScheduleDiagnostic.Provenance
    ) -> ScheduleLoad {
        ScheduleLoad(definition: nil, diagnostics: [finding.diagnostic(schedule: schedule, provenance: provenance)])
    }
}
