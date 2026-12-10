import Foundation

/// One coordinated access to a file or a folder (`NSFileCoordinator`).
///
/// A sync engine that presents the item can give the current version before
/// a read, and can see a write or a delete. The coordinated read of
/// `AgentCatalogBuilder` and the coordinated writes and deletes of
/// `AgentWriter` and of `ScheduleWriter` use this one helper. Each caller
/// maps a ``Failure`` to its own error type; a writer error type conforms to
/// `CoordinatedWriteError`.
enum FileCoordination {
    /// The kind of a coordinated access, with the options of the coordinator.
    enum Access {
        /// A coordinated read with these options.
        case reading(NSFileCoordinator.ReadingOptions)

        /// A coordinated write (also a delete) with these options.
        case writing(NSFileCoordinator.WritingOptions)
    }

    /// A coordinated access that the file coordinator could not do.
    struct Failure: Error {
        /// The description of the error of the file coordinator.
        let reason: String
    }

    /// The reason of a ``Failure`` when the coordinator gives no error but
    /// does not run the access.
    private static let accessNotRunReason = "the file coordinator did not run the access"

    /// The reason of a ``Failure`` when a cancel came before the access.
    private static let cancelledReason = "the coordinated access was cancelled"

    /// Makes the coordinator of each access. The default is a new
    /// `NSFileCoordinator` with no presenter. A test gives a coordinator that
    /// holds the access until a cancel.
    @TaskLocal static var makeCoordinator: @Sendable () -> any FileCoordinating = {
        NSFileCoordinator(filePresenter: nil)
    }

    /// The cancel of the accesses of the current task, or `nil` for none
    /// (``cancellable(_:)``).
    @TaskLocal static var cancel: FileCoordinationCancel?

    /// Runs `body`, whose coordinated accesses a cancel of the task of the
    /// caller cancels: the handler calls `cancel()` of each coordinator that
    /// waits, thus a read that a file coordination holds ends at once. Then
    /// the call throws `CancellationError`, and the value of `body` is dropped.
    ///
    /// - Parameter body: The work with the coordinated accesses.
    /// - Returns: What `body` gave.
    /// - Throws: `CancellationError` when the task of the caller is cancelled.
    static func cancellable<Value>(_ body: () -> Value) async throws -> Value {
        let cancel = FileCoordinationCancel()
        return try await withTaskCancellationHandler {
            let value = $cancel.withValue(cancel) { body() }
            try Task.checkCancellation()
            return value
        } onCancel: {
            cancel.cancel()
        }
    }

    /// Runs `body` in a coordinated access to the item at `url`.
    ///
    /// When the coordination fails, `body` does not run.
    ///
    /// - Parameters:
    ///   - access: The kind of the access, with the options of the
    ///     coordinator.
    ///   - url: The file or the folder.
    ///   - body: The access. It gets the URL that the coordinator gives.
    /// - Returns: What `body` gave, or the failure of the coordination.
    static func run<Value>(
        _ access: Access, at url: URL, _ body: (URL) -> Value
    ) -> Result<Value, Failure> {
        var value: Value?
        var coordinationError: NSError?
        let coordinator = makeCoordinator()
        if let cancel, !cancel.begin(coordinator) {
            return .failure(Failure(reason: cancelledReason))
        }
        defer { cancel?.end(coordinator) }
        switch access {
        case .reading(let options):
            coordinator.coordinate(readingItemAt: url, options: options, error: &coordinationError) { value = body($0) }
        case .writing(let options):
            coordinator.coordinate(writingItemAt: url, options: options, error: &coordinationError) { value = body($0) }
        }
        if let coordinationError {
            return .failure(Failure(reason: coordinationError.localizedDescription))
        }
        guard let value else {
            return .failure(Failure(reason: accessNotRunReason))
        }
        return .success(value)
    }
}

/// One coordinator of a coordinated access: `NSFileCoordinator`, or the
/// coordinator of a test that holds the access until a cancel.
protocol FileCoordinating: AnyObject {
    /// Runs `reader` in a coordinated read of the item at `url`.
    func coordinate(
        readingItemAt url: URL, options: NSFileCoordinator.ReadingOptions, error outError: NSErrorPointer,
        byAccessor reader: (URL) -> Void)

    /// Runs `writer` in a coordinated write of the item at `url`.
    func coordinate(
        writingItemAt url: URL, options: NSFileCoordinator.WritingOptions, error outError: NSErrorPointer,
        byAccessor writer: (URL) -> Void)

    /// Ends the access that waits, or the next one, with an error: the
    /// accessor does not run.
    func cancel()
}

extension NSFileCoordinator: FileCoordinating {}

/// The coordinators of the accesses of one task, which a cancel of that task
/// cancels (``FileCoordination/cancellable(_:)``).
///
/// `NSFileCoordinator.cancel()` is safe from any thread. A lock guards each
/// access to the state, thus the type is `Sendable`.
// The invariant: `lock` guards each read and write of `coordinators` and `isCancelled`, and the one
// call on a stored coordinator, `cancel()`, is safe from any thread. A `Mutex` cannot hold the
// coordinators, because `NSFileCoordinator` is not `Sendable`.
// swiftlint:disable:next no_unchecked_sendable
final class FileCoordinationCancel: @unchecked Sendable {
    /// The lock of the state.
    private let lock = NSLock()

    /// The coordinator of each access that runs now.
    private var coordinators: [ObjectIdentifier: any FileCoordinating] = [:]

    /// `true` after ``cancel()``.
    private var isCancelled = false

    /// Adds the coordinator of an access that starts.
    ///
    /// - Parameter coordinator: The coordinator.
    /// - Returns: `false` when the cancel came before: the access must not
    ///   start.
    func begin(_ coordinator: any FileCoordinating) -> Bool {
        lock.withLock {
            guard !isCancelled else { return false }
            coordinators[ObjectIdentifier(coordinator)] = coordinator
            return true
        }
    }

    /// Removes the coordinator of an access that ended.
    ///
    /// - Parameter coordinator: The coordinator.
    func end(_ coordinator: any FileCoordinating) {
        lock.withLock { _ = coordinators.removeValue(forKey: ObjectIdentifier(coordinator)) }
    }

    /// Cancels each access that runs now, and each later one.
    func cancel() {
        let running = lock.withLock {
            isCancelled = true
            return Array(coordinators.values)
        }
        for coordinator in running {
            coordinator.cancel()
        }
    }
}

/// The error type of a writer that writes or deletes through
/// `FileCoordination`. The two cases of a coordinated write that failed are
/// two cases of the error type, thus `FileCoordination` maps each failure
/// once, for each writer.
protocol CoordinatedWriteError: Error {
    /// The file coordinator could not coordinate the access.
    ///
    /// - Parameter reason: The description of the error of the coordinator.
    /// - Returns: The error.
    static func coordinationFailed(_ reason: String) -> Self

    /// The file system refused the write or the delete.
    ///
    /// - Parameter reason: The description of the error of the file system.
    /// - Returns: The error.
    static func writeFailed(_ reason: String) -> Self
}

extension FileCoordination {
    /// Writes `content` to the file at `url` in one coordinated write, and
    /// makes each folder that the path needs. A sync engine that presents
    /// the file sees the change.
    ///
    /// - Parameters:
    ///   - content: The full text of the file.
    ///   - url: The file.
    ///   - failure: The error type of the writer.
    /// - Throws: `coordinationFailed` or `writeFailed` of `failure`.
    static func write<Failure: CoordinatedWriteError>(
        _ content: String, to url: URL, failingWith failure: Failure.Type
    ) throws(Failure) {
        try coordinateWrite(url, options: .forReplacing, failingWith: failure) { coordinated in
            try FileManager.default.createDirectory(
                at: coordinated.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: coordinated, options: .atomic)
        }
    }

    /// Deletes the file or the folder at `url` in one coordinated write.
    ///
    /// - Parameters:
    ///   - url: The file or the folder.
    ///   - failure: The error type of the writer.
    /// - Throws: `coordinationFailed` or `writeFailed` of `failure`.
    static func delete<Failure: CoordinatedWriteError>(
        _ url: URL, failingWith failure: Failure.Type
    ) throws(Failure) {
        try coordinateWrite(url, options: .forDeleting, failingWith: failure) { coordinated in
            try FileManager.default.removeItem(at: coordinated)
        }
    }

    /// Runs `access` in a coordinated write of the item at `url`. This is the
    /// one place that maps a failure of a coordinated write to the error of a
    /// writer.
    ///
    /// - Parameters:
    ///   - url: The item.
    ///   - options: The options of the coordinated write.
    ///   - failure: The error type of the writer.
    ///   - access: The change. It gets the URL that the coordinator gives.
    /// - Throws: `coordinationFailed` when the coordination fails, then
    ///   `access` does not run. `writeFailed` when `access` throws.
    private static func coordinateWrite<Failure: CoordinatedWriteError>(
        _ url: URL, options: NSFileCoordinator.WritingOptions, failingWith failure: Failure.Type,
        _ access: (URL) throws -> Void
    ) throws(Failure) {
        let outcome = run(.writing(options), at: url) { coordinated in
            Result { try access(coordinated) }
        }
        switch outcome {
        case .failure(let failure):
            throw .coordinationFailed(failure.reason)
        case .success(.failure(let accessError)):
            throw .writeFailed(accessError.localizedDescription)
        case .success(.success):
            return
        }
    }
}
