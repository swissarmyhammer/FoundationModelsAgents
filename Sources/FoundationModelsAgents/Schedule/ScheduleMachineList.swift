import Foundation
import FoundationModelsExtras

/// One Mac of the user, as the list of the Macs gives it.
struct ScheduleMachine: Equatable, Sendable {
    /// The opaque id of the Mac: the `machine` key of each schedule that it
    /// fires.
    let id: String

    /// The display name of the Mac, or `nil` when no source names it.
    let name: String?

    /// Whether the Mac is this Mac.
    let isThisMac: Bool

    /// The modification time of the machines file of the Mac, or `nil` for a
    /// Mac with no machines file.
    let lastSeen: Date?

    /// Makes this Mac.
    ///
    /// - Parameters:
    ///   - id: The id of this Mac.
    ///   - name: The display name that the host gives.
    ///   - lastSeen: The modification time of its machines file, or `nil`.
    /// - Returns: The Mac.
    static func makeThisMac(id: String, name: String, lastSeen: Date? = nil) -> ScheduleMachine {
        ScheduleMachine(id: id, name: name, isThisMac: true, lastSeen: lastSeen)
    }
}

/// The list of the Macs of the user: this Mac, each Mac of a machines file of
/// the user layer (``ScheduleMachineFiles``), and each Mac that the `machine`
/// key of a schedule file names.
///
/// Each id is one entry. This Mac has the name that its host gives. Another
/// Mac has the name of its machines file, else the `machineName` of the
/// newest schedule file that names the Mac and holds a name. A schedule file
/// that holds no `machineName` gives the id only.
struct ScheduleMachineList: Equatable, Sendable {
    /// The Macs: this Mac first, then the other Macs by name, a Mac with no
    /// name last, and then by id.
    let machines: [ScheduleMachine]

    /// Why a source of the list did not read, for a model.
    let problems: [String]

    /// Makes the list.
    ///
    /// - Parameters:
    ///   - id: The id of this Mac.
    ///   - name: The display name of this Mac.
    ///   - files: The read of the machines files.
    ///   - definitions: The schedules of the catalog.
    init(thisMac id: String, named name: String, files: ScheduleMachineFiles.Read, definitions: [ScheduleDefinition]) {
        let filesByID = Dictionary(files.entries.map { ($0.id, $0) }) { first, _ in first }
        let scheduleNames = Self.newestNames(of: definitions)
        let otherIDs = Set(filesByID.keys).union(definitions.compactMap(\.machine)).subtracting([id])
        let thisMac = ScheduleMachine.makeThisMac(id: id, name: name, lastSeen: filesByID[id]?.modified)
        let others = otherIDs.map { other in
            ScheduleMachine(
                id: other, name: filesByID[other]?.name ?? scheduleNames[other], isThisMac: false,
                lastSeen: filesByID[other]?.modified)
        }
        machines = [thisMac] + others.sorted(by: Self.isOrderedBefore)
        problems = files.problems
    }

    /// Gives the Mac with an id.
    ///
    /// - Parameter id: The id of the Mac.
    /// - Returns: The Mac, or `nil` when the list has no Mac with the id.
    func machine(id: String) -> ScheduleMachine? {
        machines.first { $0.id == id }
    }

    /// Gives the `machineName` of the newest schedule file that names each
    /// Mac and holds a name.
    ///
    /// - Parameter definitions: The schedules of the catalog.
    /// - Returns: The name, by the id of the Mac.
    private static func newestNames(of definitions: [ScheduleDefinition]) -> [String: String] {
        let named = definitions.compactMap { definition -> (id: String, name: String, modified: Date)? in
            guard let id = definition.machine, let name = definition.machineName else {
                return nil
            }
            let modified = FileDates(of: definition.url).updated ?? .distantPast
            return (id, name, modified)
        }
        return Dictionary(grouping: named, by: \.id).compactMapValues { pairs in
            pairs.max { $0.modified < $1.modified }?.name
        }
    }

    /// Gives whether one other Mac comes before another in the list: by
    /// name, a Mac with no name last, then by id.
    ///
    /// - Parameters:
    ///   - first: One Mac.
    ///   - second: The other Mac.
    /// - Returns: `true` when `first` comes first.
    private static func isOrderedBefore(_ first: ScheduleMachine, _ second: ScheduleMachine) -> Bool {
        switch (first.name, second.name) {
        case (let firstName?, let secondName?) where firstName.localizedStandardCompare(secondName) != .orderedSame:
            firstName.localizedStandardCompare(secondName) == .orderedAscending
        case (.some, .none):
            true
        case (.none, .some):
            false
        default:
            first.id < second.id
        }
    }
}
