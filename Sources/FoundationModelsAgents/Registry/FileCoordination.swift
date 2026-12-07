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
        let coordinator = NSFileCoordinator(filePresenter: nil)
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
