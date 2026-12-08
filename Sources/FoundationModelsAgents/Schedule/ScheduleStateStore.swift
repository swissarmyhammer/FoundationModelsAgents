/// Stores the record of each schedule that this machine fires.
///
/// The host implements it, as for ``AgentScheduleStore``: this package reads
/// and writes no state file. The records are a fact of this machine. Thus
/// the host keeps them out of each synced folder, for example in the app
/// container.
///
/// ``ScheduleRunner`` reads each record one time, in `start()`, and then
/// saves each record that changes, in full. A later save of a record
/// replaces the earlier one.
public protocol ScheduleStateStore: Sendable {
    /// Reads each saved record.
    ///
    /// - Returns: The records, in no order. One record for each id.
    /// - Throws: The error of the store.
    func load() async throws -> [ScheduleRecord]

    /// Saves one record in place of the saved record with the same id.
    ///
    /// - Parameter record: The record.
    /// - Throws: The error of the store.
    func save(_ record: ScheduleRecord) async throws

    /// Deletes the saved records of some schedules. The runner calls it only
    /// at the empty of the Trash, for a schedule whose file is gone for good.
    ///
    /// - Parameter ids: The ids of the schedules. An id with no record is no
    ///   error.
    /// - Throws: The error of the store.
    func delete(_ ids: [String]) async throws
}
