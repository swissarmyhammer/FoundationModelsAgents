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

    /// One machines file that read.
    struct Entry: Equatable, Sendable {
        /// The id of the Mac: the name of the file with no extension.
        let id: String

        /// The display name of the Mac.
        let name: String

        /// The modification time of the file: the last start of the
        /// scheduler of that Mac that the sync gave, or `nil` when the file
        /// system gives no time.
        let modified: Date?
    }

    /// What one read of the folder of the machines files gave.
    struct Read: Equatable, Sendable {
        /// Each file that read, in the order of the ids.
        var entries: [Entry] = []

        /// Why the read did not give a folder or a file, for a model: one
        /// text for each folder or file that did not read.
        var problems: [String] = []
    }

    /// Reads each machines file of the folder. A missing folder and a file
    /// that does not decode give a problem, never an error: the list of the
    /// Macs then comes from the other sources. A file whose name does not
    /// end in `.json`, and a hidden file, are not machines files.
    ///
    /// - Parameter localLayers: The local layers, lowest precedence first.
    /// - Returns: The files that read, and the problems.
    static func read(in localLayers: [DotfolderStack.Layer]) -> Read {
        guard let folder = folder(in: localLayers) else {
            return Read(problems: ["No local layer is a user layer, thus there are no machines files."])
        }
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        } catch {
            return Read(
                problems: [
                    "The folder \(folder.path) of the machines files does not read: \(error.localizedDescription) "
                        + "The list has this Mac and the Macs of the schedule files."
                ])
        }
        let files = names.sorted().compactMap { name in readFile(named: name, in: folder) }
        return Read(entries: files.compactMap(\.entry), problems: files.compactMap(\.problem))
    }

    /// What the read of one file of the folder gave: an entry, or a problem.
    private enum FileRead {
        /// The file read.
        case read(Entry)

        /// The file did not read, for the reason of the text.
        case failed(String)

        /// The entry of a file that read, or `nil`.
        var entry: Entry? {
            guard case .read(let entry) = self else { return nil }
            return entry
        }

        /// The problem of a file that did not read, or `nil`.
        var problem: String? {
            guard case .failed(let problem) = self else { return nil }
            return problem
        }
    }

    /// Reads one file of the folder.
    ///
    /// - Parameters:
    ///   - name: The name of the file.
    ///   - folder: The folder of the machines files.
    /// - Returns: The read, or `nil` for a file that is not a machines file.
    private static func readFile(named name: String, in folder: URL) -> FileRead? {
        let file = folder.appending(path: name, directoryHint: .notDirectory)
        let id = file.deletingPathExtension().lastPathComponent
        guard file.pathExtension == fileExtension, isFileName(id) else {
            return nil
        }
        do {
            let content = try JSONDecoder().decode(Content.self, from: Data(contentsOf: file))
            return .read(Entry(id: id, name: content.name, modified: modificationDate(of: file)))
        } catch {
            return .failed(
                "The machines file \(file.path) does not read as { \"name\": text }, thus the list does not use it: "
                    + error.localizedDescription)
        }
    }

    /// Gives the modification time of a file. It reads the file system each
    /// time, because a `URL` keeps the resource values that it read.
    ///
    /// - Parameter file: The file.
    /// - Returns: The time, or `nil` when the file system gives none.
    static func modificationDate(of file: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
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
