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

    /// Makes a catalog.
    ///
    /// - Parameters:
    ///   - definitions: Each schedule that loaded. Each id occurs one time.
    ///   - diagnostics: Each diagnostic of the read, in order.
    init(definitions: [ScheduleDefinition], diagnostics: [ScheduleDiagnostic]) {
        self.definitions = definitions.sorted { $0.id < $1.id }
        self.diagnostics = diagnostics
        self.definitionsByID = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
    }

    /// Finds the schedule with the id `id`.
    ///
    /// - Parameter id: The id of the schedule: the name of its folder.
    /// - Returns: The schedule, or `nil` when no schedule of this catalog
    ///   has the id.
    public func definition(named id: String) -> ScheduleDefinition? {
        definitionsByID[id]
    }
}
