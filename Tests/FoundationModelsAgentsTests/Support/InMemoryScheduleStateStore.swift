@testable import FoundationModelsAgents

/// A ``ScheduleStateStore`` in memory, for the tests only. A host stores the
/// records in a file of its own.
actor InMemoryScheduleStateStore: ScheduleStateStore {
    /// The saved records, by id.
    private var records: [String: ScheduleRecord]

    /// Makes a store that holds `records`.
    ///
    /// - Parameter records: The saved records of the last process. The
    ///   default is none.
    init(records: [ScheduleRecord] = []) {
        self.records = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
    }

    /// Gives each saved record.
    ///
    /// - Returns: The records.
    func load() -> [ScheduleRecord] {
        Array(records.values)
    }

    /// Saves one record.
    ///
    /// - Parameter record: The record.
    func save(_ record: ScheduleRecord) {
        records[record.id] = record
    }

    /// Gives the saved record of one schedule.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: The record, or `nil`.
    func record(of id: String) -> ScheduleRecord? {
        records[id]
    }
}

/// A ``ScheduleStateStore`` that holds no record and cannot save one.
struct FailingScheduleStateStore: ScheduleStateStore {
    /// The error of each save.
    struct SaveFailure: Error {}

    /// Gives no record.
    ///
    /// - Returns: No record.
    func load() -> [ScheduleRecord] {
        []
    }

    /// Fails.
    ///
    /// - Parameter record: The record that is not saved.
    /// - Throws: ``SaveFailure``.
    func save(_ record: ScheduleRecord) throws {
        throw SaveFailure()
    }
}
