import Foundation

/// The folder that a firing of a schedule starts its root session in.
public enum ScheduleFiringFolder: Sendable, Equatable {
    /// A folder that the schedule names: the project folder of a schedule of
    /// a project layer, or the `folder` of a schedule of the user layer.
    case folder(URL)

    /// The schedule names no folder. The host makes a new empty folder for
    /// the schedule in its app container, and starts the session there.
    ///
    /// This package does not make the folder and does not set its path: the
    /// host does. The host of FoundationModelsACPAgent uses
    /// `<local>/schedules/folders/<schedule id>/`: one folder for each
    /// schedule, which each firing of that schedule uses again.
    case newFolder
}

extension ScheduleDefinition {
    /// The folder rule: the folder that each firing of the schedule starts
    /// its root session in.
    ///
    /// A schedule of a project layer starts in its project folder: the
    /// folder that holds the layer root `.agents/`. A schedule of the user
    /// layer starts in its `folder`, which the read of the file already
    /// expanded from `~`. A schedule of the user layer with no `folder` gives
    /// ``ScheduleFiringFolder/newFolder``.
    public var firingFolder: ScheduleFiringFolder {
        switch layer {
        case .project: .folder(provenance.layerRoot.deletingLastPathComponent())
        case .user: folder.map(ScheduleFiringFolder.folder) ?? .newFolder
        }
    }
}
