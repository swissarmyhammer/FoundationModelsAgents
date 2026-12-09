import FolderWatch

/// The one folder watcher of the test process.
///
/// Each `FolderWatcher` is one FSEvents stream, and fseventsd can refuse a
/// stream when a process has too many. Thus each router and each session
/// directory of the tests takes this one watcher. It is a real watcher: the
/// session directory reads the `inbox/` folder of each live durable session
/// through it, as in a host.
enum TestFolderWatcher {
    /// The watcher.
    static let shared = FolderWatcher()
}
