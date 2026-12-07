import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras

/// The paths and the texts of the schedule files that the schedule catalog
/// tests write, and the build of a catalog over temporary layers.
///
/// A schedule is `<layer root>/schedules/<id>/SCHEDULE.md`. The folder name
/// is the id, the frontmatter gives the keys, and the body is the prompt.
enum ScheduleFixture {
    /// The id of the schedule that most rows write.
    static let id = "daily-report"

    /// The prompt of each schedule that a row writes.
    static let prompt = "Write the daily report.\n"

    /// A cron schedule in its normalized form: 09:00 on each weekday.
    static let cron = "0 9 * * 1-5"

    /// The `schedule` line of a valid schedule.
    static let scheduleLine = "schedule: \"\(cron)\""

    /// The fence line that opens and closes a frontmatter block.
    private static let fence = "---"

    /// Gives the path of the document of `id`, relative to the layer root.
    ///
    /// - Parameter id: The id of the schedule: the name of its folder.
    /// - Returns: `schedules/<id>/SCHEDULE.md`.
    static func documentPath(of id: String = id) -> String {
        "schedules/\(id)/SCHEDULE.md"
    }

    /// Gives the text of a schedule file.
    ///
    /// - Parameters:
    ///   - lines: The lines of the frontmatter, with no fences.
    ///   - body: The body: the prompt.
    /// - Returns: The full text of the file.
    static func text(_ lines: [String] = [scheduleLine], body: String = prompt) -> String {
        ([fence] + lines + [fence]).joined(separator: "\n") + "\n" + body
    }

    /// Builds the schedule catalog of one temporary layer that holds
    /// `files`.
    ///
    /// The build reads each file before it returns, thus the layer is
    /// removed after the build.
    ///
    /// - Parameters:
    ///   - files: The text of each file, by its path relative to the root.
    ///   - source: The source of the layer. The default is `user`.
    /// - Returns: The catalog.
    /// - Throws: The error of the file system.
    static func catalog(
        of files: [String: String], source: DotfolderStack.Source = .user
    ) throws -> ScheduleCatalog {
        let layer = try TemporaryLayer.make(holding: files)
        defer { try? layer.delete() }
        return ScheduleCatalogBuilder.build(localLayers: [layer.layer(source: source)])
    }

    /// Builds the schedule catalog of one temporary layer that holds the one
    /// schedule `id` with `text`.
    ///
    /// - Parameters:
    ///   - text: The text of `schedules/<id>/SCHEDULE.md`.
    ///   - source: The source of the layer. The default is `user`.
    /// - Returns: The catalog.
    /// - Throws: The error of the file system.
    static func catalog(holding text: String, source: DotfolderStack.Source = .user) throws -> ScheduleCatalog {
        try catalog(of: [documentPath(): text], source: source)
    }

    /// Reads the one schedule `id` of a file with the frontmatter `lines`.
    ///
    /// - Parameter lines: The lines of the frontmatter, with no fences.
    /// - Returns: The schedule, or `nil` when the file does not load.
    /// - Throws: The error of the file system.
    static func definition(_ lines: [String]) throws -> ScheduleDefinition? {
        try catalog(holding: text(lines)).definition(named: id)
    }
}
