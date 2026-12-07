import Foundation

/// One coordinated access to a file or a folder (`NSFileCoordinator`).
///
/// A sync engine that presents the item can give the current version before
/// a read, and can see a write or a delete. The coordinated read of
/// `AgentCatalogBuilder` and the coordinated writes and deletes of
/// `AgentWriter` and of `ScheduleWriter` use this one helper. Each caller
/// maps a ``Failure`` or a ``WriteFailure`` to its own error type.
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

extension FileCoordination {
    /// Why a coordinated write or a coordinated delete did not change the
    /// item. Each writer maps it to its own error type.
    enum WriteFailure: Error, Equatable {
        /// The file coordinator could not coordinate the access. The value is
        /// the description of its error.
        case coordinationFailed(String)

        /// The file system refused the write or the delete. The value is the
        /// description of its error.
        case writeFailed(String)
    }

    /// Writes `content` to the file at `url` in one coordinated write, and
    /// makes each folder that the path needs. A sync engine that presents
    /// the file sees the change.
    ///
    /// - Parameters:
    ///   - content: The full text of the file.
    ///   - url: The file.
    /// - Throws: ``WriteFailure``.
    static func write(_ content: String, to url: URL) throws(WriteFailure) {
        try coordinateWrite(url, options: .forReplacing) { coordinated in
            try FileManager.default.createDirectory(
                at: coordinated.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: coordinated, options: .atomic)
        }
    }

    /// Deletes the file or the folder at `url` in one coordinated write.
    ///
    /// - Parameter url: The file or the folder.
    /// - Throws: ``WriteFailure``.
    static func delete(_ url: URL) throws(WriteFailure) {
        try coordinateWrite(url, options: .forDeleting) { coordinated in
            try FileManager.default.removeItem(at: coordinated)
        }
    }

    /// Runs `access` in a coordinated write of the item at `url`.
    ///
    /// - Parameters:
    ///   - url: The item.
    ///   - options: The options of the coordinated write.
    ///   - access: The change. It gets the URL that the coordinator gives.
    /// - Throws: `coordinationFailed` when the coordination fails, then
    ///   `access` does not run. `writeFailed` when `access` throws.
    private static func coordinateWrite(
        _ url: URL, options: NSFileCoordinator.WritingOptions, _ access: (URL) throws -> Void
    ) throws(WriteFailure) {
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
