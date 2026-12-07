import FoundationModelsExtras

/// One copy of a schedule in one layer: the id, the layer, the file, and
/// whether the file is local.
struct ScheduleCopy: Sendable, Equatable {
    /// The id of the schedule: the name of its folder.
    let id: String

    /// The position of the layer in the local layers of the build.
    let layerIndex: Int

    /// The write layer of the layer: the user layer or a project layer.
    let layer: AgentWriteLayer

    /// The path of the file of the copy, relative to the layer root: the
    /// schedule document, or its placeholder.
    let path: String

    /// Whether the build can read the file.
    let state: AgentCopy.State
}

/// The schedule copies of one local layer.
///
/// Each `<root>/schedules/<id>/SCHEDULE.md` is one copy, and so is each
/// placeholder `<root>/schedules/<id>/.SCHEDULE.md.<suffix>` of a sync engine
/// (`DocumentPlaceholderName`). A child folder of `schedules/` with neither is
/// not a schedule. The scan lists the files of the layer and reads no text.
///
/// Only a layer with the source of an ``AgentWriteLayer`` holds schedules: the
/// user layer and the project layers. A `defaults` layer gives no copy.
struct ScheduleLayerScan: Sendable {
    /// The name of the folder of the schedules in a layer root.
    static let directoryName = "schedules"

    /// The name of the document of one schedule.
    static let documentName = "SCHEDULE.md"

    /// The character between the components of a path.
    private static let separator = "/"

    /// The copies of the layer, in no order.
    let copies: [ScheduleCopy]

    /// Scans one local layer.
    ///
    /// - Parameters:
    ///   - layer: The local layer.
    ///   - layerIndex: The position of the layer in the local layers of the
    ///     build.
    init(_ layer: DotfolderStack.Layer, at layerIndex: Int) {
        guard let writeLayer = AgentWriteLayer.allCases.first(where: { $0.source == layer.source }) else {
            copies = []
            return
        }
        let single = DotfolderStack(layers: [layer])
        copies = single.childDirectories(of: Self.directoryName).keys.compactMap { id in
            Self.path(of: id, in: single).map { path, state in
                ScheduleCopy(id: id, layerIndex: layerIndex, layer: writeLayer, path: path, state: state)
            }
        }
    }

    /// Gives the path of the document of `id`, relative to the layer root.
    ///
    /// - Parameter id: The id of the schedule.
    /// - Returns: `schedules/<id>/SCHEDULE.md`.
    static func documentPath(of id: String) -> String {
        [directoryName, id, documentName].joined(separator: separator)
    }

    /// Finds the file of the schedule `id` in one layer.
    ///
    /// - Parameters:
    ///   - id: The name of the schedule folder.
    ///   - stack: The stack of the one layer.
    /// - Returns: The document, or else the first placeholder of the document
    ///   by name, or `nil` when the folder holds neither.
    private static func path(of id: String, in stack: DotfolderStack) -> (String, AgentCopy.State)? {
        let document = documentPath(of: id)
        guard !stack.exists(document) else {
            return (document, .document)
        }
        let folder = [directoryName, id].joined(separator: separator)
        let placeholder = stack.urls(folder).keys.sorted().first { name in
            !name.contains(separator) && DocumentPlaceholderName.isPlaceholder(name, of: documentName)
        }
        return placeholder.map { name in ([folder, name].joined(separator: separator), .notLocal) }
    }
}
