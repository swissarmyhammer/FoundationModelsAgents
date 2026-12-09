import FolderWatch
import FoundationModelsExtras

/// The one folder watch of the live test process.
///
/// Each `FolderWatcher` is one FSEvents stream, and fseventsd can refuse a
/// stream when a process has too many. Thus each live test that watches a
/// folder uses this one watcher. A live test watches real files, thus the
/// watcher is real.
enum LiveFolderWatch {
    /// The one folder watcher of the process.
    static let watcher = FolderWatcher()

    /// The dotfolder watch service over ``watcher``, for a registry that
    /// watches its layers.
    static let service = DotfolderWatchService(folderWatcher: watcher)
}
