import Foundation

/// The dates of the file of one agent. The search uses them when the
/// frontmatter has no `created` or `updated` key.
struct AgentFileDates: Sendable, Equatable {
    /// The time when the file was made, or `nil` when the file system does
    /// not tell it.
    let created: Date?

    /// The time of the last change of the file, or `nil` when the file system
    /// does not tell it.
    let updated: Date?

    /// Reads the dates of a file.
    ///
    /// - Parameter url: The URL of the file.
    init(of url: URL) {
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        created = values?.creationDate
        updated = values?.contentModificationDate
    }
}
