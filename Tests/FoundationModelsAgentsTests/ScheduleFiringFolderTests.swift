import Foundation
@testable import FoundationModelsAgents
import Testing

/// Pins the folder rule of a firing: a schedule of a project layer starts in
/// its project folder, a schedule of the user layer starts in its `folder`,
/// and a schedule of the user layer with no `folder` asks the host for a new
/// folder.
@Suite("Schedule firing folder")
struct ScheduleFiringFolderTests {
    /// The `folder` value of a user schedule, as an absolute path.
    static let absoluteFolder = "/Users/Shared/Reports"

    /// The `folder` value of a user schedule, from the home folder.
    static let homeFolder = "~/Reports"

    /// Gives the folder rule of the one schedule of a user layer with the
    /// frontmatter `lines`.
    ///
    /// - Parameter lines: The lines of the frontmatter.
    /// - Returns: The folder of a firing.
    /// - Throws: The error of the file system, or when the schedule does not
    ///   load.
    static func userFolder(_ lines: [String]) throws -> ScheduleFiringFolder {
        try #require(try ScheduleFixture.definition(lines)).firingFolder
    }

    /// Gives the canonical path of the URL of a ``ScheduleFiringFolder/folder(_:)``.
    ///
    /// - Parameter folder: The folder of a firing.
    /// - Returns: The canonical path.
    /// - Throws: When the folder is ``ScheduleFiringFolder/newFolder``, which
    ///   has no URL.
    static func path(of folder: ScheduleFiringFolder) throws -> String {
        try #require(folder.url).canonicalPath
    }

    @Test("a schedule of a project layer starts in its project folder: the folder of the layer root")
    func projectScheduleStartsInItsProjectFolder() throws {
        let layer = try TemporaryLayer.make(holding: [ScheduleFixture.documentPath(): ScheduleFixture.text()])
        defer { try? layer.delete() }
        let catalog = ScheduleCatalogBuilder.build(localLayers: [layer.layer(source: .project)])
        let definition = try #require(catalog.definition(named: ScheduleFixture.id))

        #expect(try Self.path(of: definition.firingFolder) == layer.container.canonicalPath)
    }

    @Test("a schedule of the user layer starts in its absolute folder")
    func userScheduleStartsInItsAbsoluteFolder() throws {
        let folder = try Self.userFolder([ScheduleFixture.scheduleLine, "folder: \(Self.absoluteFolder)"])

        #expect(try Self.path(of: folder) == URL(filePath: Self.absoluteFolder).canonicalPath)
    }

    @Test("a schedule of the user layer starts in its folder from ~, expanded to the home folder")
    func userScheduleStartsInItsHomeFolder() throws {
        let folder = try Self.userFolder([ScheduleFixture.scheduleLine, "folder: \(Self.homeFolder)"])
        let expanded = NSString(string: Self.homeFolder).expandingTildeInPath

        #expect(try Self.path(of: folder) == URL(filePath: expanded).canonicalPath)
    }

    @Test("a schedule of the user layer with no folder asks the host for a new folder")
    func userScheduleWithNoFolderAsksForANewFolder() throws {
        #expect(try Self.userFolder([ScheduleFixture.scheduleLine]) == .newFolder)
    }
}

extension ScheduleFiringFolder {
    /// The URL of ``folder(_:)``, or `nil` for ``newFolder``.
    fileprivate var url: URL? {
        switch self {
        case .folder(let url): url
        case .newFolder: nil
        }
    }
}
