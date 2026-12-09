import Foundation
import FoundationModelsExtras

/// The machines files of the user layer: one file for each Mac of the user,
/// `<user layer root>/machines/<id>.json`, which holds
/// `{ "name": "<display name>" }`.
///
/// Each Mac writes only its own file, with an atomic write, at the start of
/// its scheduler (``ScheduleRunner/start()``). The sync of the user layer
/// gives each Mac the files of the other Macs of the user, thus a Mac with no
/// schedule is also in the list of the Macs. There is one file for each Mac,
/// and not one shared file: a sync of one file that two Macs change keeps one
/// version or makes a conflict copy, thus one entry is lost (decided
/// 2026-12-08).
///
/// The folder is in the root of the highest user layer of the local layers,
/// the layer of the facts files (``CatalogFactsLocation``). The name of the
/// file is the opaque id of the Mac, never its display name.
enum ScheduleMachineFiles {
    /// The name of the folder of the machines files in the user layer root.
    static let folderName = "machines"

    /// The extension of a machines file.
    static let fileExtension = "json"

    /// The character that starts the name of a hidden file.
    private static let hiddenFilePrefix = "."

    /// The character that separates the parts of a path.
    private static let pathSeparator = "/"

    /// The content of one machines file.
    struct Content: Codable, Equatable, Sendable {
        /// The display name of the Mac, as its host gives it.
        let name: String
    }

    /// Gives the folder of the machines files.
    ///
    /// - Parameter localLayers: The local layers, lowest precedence first.
    /// - Returns: `<user layer root>/machines`, or `nil` when no local layer
    ///   is a user layer.
    static func folder(in localLayers: [DotfolderStack.Layer]) -> URL? {
        CatalogFactsLocation.userLayerIndex(in: localLayers).map { index in
            localLayers[index].root.appending(path: folderName, directoryHint: .isDirectory)
        }
    }

    /// Writes the machines file of one Mac, with an atomic write: a new file
    /// takes the place of the old file in one step, thus a reader never
    /// reads a part of the file.
    ///
    /// - Parameters:
    ///   - id: The id of the Mac: the name of its file.
    ///   - name: The display name of the Mac.
    ///   - localLayers: The local layers, lowest precedence first.
    /// - Returns: The file, or `nil` when no local layer is a user layer: then
    ///   there is no machines file.
    /// - Throws: ``ScheduleMachineFileError/invalidID(_:)`` for an id that is
    ///   not the name of a file, or the error of the file system or of the
    ///   encoder.
    @discardableResult
    static func write(id: String, name: String, in localLayers: [DotfolderStack.Layer]) throws -> URL? {
        guard isFileName(id) else {
            throw ScheduleMachineFileError.invalidID(id)
        }
        guard let folder = folder(in: localLayers) else {
            return nil
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let url = folder.appending(path: "\(id).\(fileExtension)", directoryHint: .notDirectory)
        try encoder.encode(Content(name: name)).write(to: url, options: .atomic)
        return url
    }

    /// Gives whether an id can be the name of a file in the folder: it holds
    /// text, no path separator, and it does not start a hidden file.
    ///
    /// - Parameter id: The id of a Mac.
    /// - Returns: `true` when the id can be the name of a file.
    static func isFileName(_ id: String) -> Bool {
        !id.isEmpty && !id.contains(pathSeparator) && !id.hasPrefix(hiddenFilePrefix)
    }
}

/// A machines file that ``ScheduleMachineFiles`` cannot write.
enum ScheduleMachineFileError: Error, Equatable {
    /// The id of the Mac cannot be the name of a file: it is empty, holds a
    /// path separator, or starts a hidden file.
    case invalidID(String)
}
