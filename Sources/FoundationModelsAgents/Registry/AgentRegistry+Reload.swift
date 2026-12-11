import Foundation
import FoundationModelsExtras
import Synchronization

extension AgentRegistry {
    /// Each new catalog of the registry.
    ///
    /// Each access makes a subscription of its own. Thus two readers each get
    /// each catalog. The stream gets each catalog that a build swaps in after
    /// the access: the build of `load()`, of `reload()`, of a watched change,
    /// and of a `layerUpdates` value. A burst of changes gives one final
    /// catalog, which holds the last state of the files.
    ///
    /// A build publishes its catalog here before the change log of the
    /// `agents` endpoint has the change of the catalog. Thus a reader that
    /// reads the root `cursor` of the endpoint at once for a catalog of this
    /// stream can get the cursor before that change. A subscription to
    /// `changes(after:)` with that cursor then gives the change of the
    /// catalog again: the reader sees a change two times, and never misses
    /// one. The `reload()` call of the build returns after the change is in
    /// the log.
    ///
    /// The stream finishes when the registry is released.
    public var onReload: AsyncStream<AgentCatalog> {
        reloads.subscribe()
    }

    /// Gives each new catalog to a stream that the caller owns, as
    /// ``onReload`` does.
    ///
    /// A build gives its catalog to `continuation` in the call of `load()`
    /// or `reload()`, before that call returns. Thus a caller that finishes
    /// `continuation` after a reload still reads the catalog of that reload
    /// from its stream. ``ScheduleRunner`` follows the reloads this way.
    ///
    /// - Parameter continuation: The continuation of the stream. The registry
    ///   drops it when the caller finishes it, and finishes it when the
    ///   registry is released.
    func followReloads(into continuation: AsyncStream<AgentCatalog>.Continuation) {
        reloads.subscribe(continuation)
    }

    /// Stops the follow of the changes: the watch of the layer roots and
    /// the task of the `layerUpdates` values of the provider.
    ///
    /// A host calls it when it does not use the registry for a time but
    /// keeps it, for example for a closed session. After the call, a change
    /// of a layer gives no reload and no new catalog. `catalog()` gives the
    /// last catalog. A later `load()` or `reload()` reads the files again and
    /// publishes its catalog, but it does not start a watch again.
    ///
    /// The call waits until a reload that a change started is complete.
    /// Thus no catalog of a change comes after the call returns.
    ///
    /// A second call does nothing. A call before `load()` stops the registry
    /// before it watches. A registry with no watch service and no provider
    /// follows no change, thus the call does nothing.
    public func stopWatching() async {
        await reloads.stop()
    }

    /// The count of the live reload loops of the process, for a test of a
    /// host: for example, a test that a shutdown leaves no registry that
    /// follows changes. Import it with
    /// `@_spi(Testing) import FoundationModelsAgents`.
    ///
    /// A registry has one reload loop. The loop is live from the first
    /// `load()` or `reload()`, which starts to follow the changes, until
    /// ``stopWatching()`` or the release of the registry. This is true also
    /// for a registry with no watch service. A registry that was not loaded,
    /// or that was stopped before its first load, is not in the count.
    ///
    /// The count is for the whole process. Thus a test compares it with the
    /// value that it read before it made its registries, and no other code of
    /// the process makes or stops a registry between the two reads.
    @_spi(Testing)
    public static var liveReloadLoopCount: Int {
        LiveReloadLoopCounter.process.count
    }
}

/// Follows the changes of the layers of one `AgentRegistry`, and publishes
/// each new catalog.
///
/// The `init` of the loop makes a stream of reload requests and reads no
/// file. Each build of the registry calls `follow(registry:layerUpdates:)`
/// before it reads the provider, and `watch(layers:service:conflictVersions:)` before
/// it reads the agent files. Thus a change during the build gives one more reload, and the build
/// loses no change.
///
/// The first `follow` call starts one task that calls `reload()` for each
/// request, and one task that makes a request for each `layerUpdates` value.
/// `watch(layers:service:conflictVersions:)` keeps a `DotfolderStackWatch` of
/// the watched layers, a task that makes a request for each change of a
/// watched layer, and a task that makes a request for each change of a
/// conflict version under the layer roots. The watch uses the
/// `DotfolderWatchService` of the host, thus the one `FolderWatcher` of the
/// process.
///
/// The request stream keeps one request at the most. Thus a burst of
/// requests while a reload runs gives one more reload, and that reload reads
/// the last state of the files.
///
/// `stop()` stops the watch and the tasks, and no later call starts
/// them again. The `deinit` stops the watch, cancels the tasks, and
/// finishes each `onReload` stream. The task that calls `reload()` keeps a weak reference to
/// the registry. Thus the registry is released when the host releases it.
///
/// The loop is in the count of the live loops (``LiveReloadLoopCounter``)
/// from its first start of the follow or of a watch until `stop()` or the
/// `deinit`.
final class AgentReloadLoop: Sendable {
    /// The watch of the watched layers.
    private struct Watch {
        /// The layers that the watch watches, in layer order.
        fileprivate let layers: [DotfolderStack.Layer]

        /// The watch of the layers, which is started. The release of the
        /// last reference stops it.
        fileprivate let watch: DotfolderStackWatch

        /// The task that makes a request for each change of a watched layer.
        fileprivate let changeTask: Task<Void, Never>

        /// The task that makes a request for each change of a conflict
        /// version under the layer roots.
        fileprivate let conflictTask: Task<Void, Never>

        /// Cancels the two tasks. The release of this value then releases
        /// the watch, which stops it. The end of the task of the conflict
        /// versions removes their file presenters.
        ///
        /// - Returns: The two tasks.
        @discardableResult
        fileprivate func stop() -> [Task<Void, Never>] {
            changeTask.cancel()
            conflictTask.cancel()
            return [changeTask, conflictTask]
        }
    }

    /// The tasks of a loop that follows the changes.
    private struct Following {
        /// The task that calls `reload()` for each request.
        fileprivate let requestTask: Task<Void, Never>

        /// The task that makes a request for each `layerUpdates` value, or
        /// `nil` for a registry with no marketplace provider.
        fileprivate let updatesTask: Task<Void, Never>?

        /// Cancels the two tasks.
        ///
        /// - Returns: The two tasks.
        @discardableResult
        fileprivate func cancel() -> [Task<Void, Never>] {
            updatesTask?.cancel()
            requestTask.cancel()
            return [requestTask] + (updatesTask.map { [$0] } ?? [])
        }
    }

    /// What the loop does now.
    private enum Phase {
        /// No build ran yet. Nothing reads the request stream.
        case waiting(requests: AsyncStream<Void>)

        /// A build ran, and the tasks follow the requests and the updates.
        case following(Following)

        /// `stop()` ran. Nothing follows the changes, and nothing starts to.
        case stopped
    }

    /// The watch of the loop.
    private enum WatchState {
        /// No watch runs, and a build can start one.
        case idle

        /// A watch runs.
        case watching(Watch)

        /// `stop()` ran. No watch runs, and no build starts one.
        case stopped

        /// The layers that the watch watches, or `nil`.
        fileprivate var layers: [DotfolderStack.Layer]? {
            guard case .watching(let watch) = self else { return nil }
            return watch.layers
        }

        /// Stops the watch that runs, and changes to `next`.
        ///
        /// - Parameter next: The state after the stop.
        /// - Returns: The cancelled tasks of the watch, or none.
        @discardableResult
        fileprivate mutating func stopWatch(then next: WatchState) -> [Task<Void, Never>] {
            var tasks: [Task<Void, Never>] = []
            if case .watching(let watch) = self {
                tasks = watch.stop()
            }
            self = next
            return tasks
        }
    }

    /// The continuation of the request stream.
    private let requests: AsyncStream<Void>.Continuation

    /// The broadcaster of `onReload`.
    private let broadcaster = AsyncBroadcaster<AgentCatalog>()

    /// What the loop does now.
    private let phase: Mutex<Phase>

    /// The current watch.
    private let currentWatch = Mutex(WatchState.idle)

    /// The membership of the loop in the count of the live loops, in the
    /// counter that was current when the loop was made.
    private let membership = LiveReloadLoopCounter.current.makeMembership()

    /// The work of one request: a reload of the registry. It gives `false`
    /// when the request task must end.
    typealias Reload = @Sendable (AgentRegistry?) async -> Bool

    /// The work of one request.
    private let reloadAction: Reload

    /// Makes a loop that does not follow the changes yet. It reads no file.
    ///
    /// - Parameter reload: The work of one request. The default reloads the
    ///   registry (``reload(_:)``). A test gives a reload that it holds.
    init(reload: @escaping Reload = AgentReloadLoop.reload) {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        requests = continuation
        phase = Mutex(.waiting(requests: stream))
        reloadAction = reload
    }

    /// Stops the watch, cancels the tasks, and finishes each `onReload`
    /// stream.
    deinit {
        halt()
        requests.finish()
        broadcaster.finishAll()
    }

    /// Whether a watch watches layers now.
    var isWatching: Bool {
        currentWatch.withLock { $0.layers != nil }
    }

    /// Stops the watch and the tasks, and waits until each cancelled task
    /// ends: a reload that a request started is complete, and the file
    /// presenters of the watch are removed, when the call returns. No later
    /// `follow` or `watch` call starts them again. A second call does nothing.
    ///
    /// The wait also ends on a cancel of the caller (``TaskEndWait``): a
    /// reload that a cancel does not end, for example in a coordinated read,
    /// does not hold a host that quits or closes a project.
    func stop() async {
        for task in halt() {
            await TaskEndWait.wait(for: task)
        }
    }

    /// Stops the watch, cancels the tasks, changes the watch and the phase
    /// to `stopped`, and removes the loop from the count of the live loops.
    /// It does not wait, thus `deinit` and `stop()` share it.
    ///
    /// - Returns: The cancelled tasks, none when no build ran or the loop was
    ///   stopped before.
    @discardableResult
    private func halt() -> [Task<Void, Never>] {
        let watchTasks = currentWatch.withLock { $0.stopWatch(then: .stopped) }
        let following = phase.withLock { phase -> Following? in
            defer { phase = .stopped }
            guard case .following(let following) = phase else { return nil }
            return following
        }
        membership.end()
        return (following?.cancel() ?? []) + watchTasks
    }

    /// Makes a new `onReload` stream.
    ///
    /// - Returns: A stream that gets each catalog that `publish(_:)` gives
    ///   after this call.
    func subscribe() -> AsyncStream<AgentCatalog> {
        broadcaster.subscribe()
    }

    /// Adds a stream that the caller owns to the `onReload` streams.
    ///
    /// - Parameter continuation: The continuation of the stream.
    func subscribe(_ continuation: AsyncStream<AgentCatalog>.Continuation) {
        broadcaster.subscribe(continuation)
    }

    /// Gives a new catalog to each `onReload` stream.
    ///
    /// - Parameter catalog: The catalog that a build swapped in.
    func publish(_ catalog: AgentCatalog) {
        broadcaster.publish(catalog)
    }

    /// Starts to follow the requests and the `layerUpdates` values. Only the
    /// first call does work.
    ///
    /// - Parameters:
    ///   - registry: The registry to reload. The loop keeps a weak reference.
    ///   - layerUpdates: Gives the `layerUpdates` stream of the provider, or
    ///     `nil` for no provider. Each access of `layerUpdates` makes a
    ///     subscription, thus the loop calls this one time only.
    func follow(registry: AgentRegistry, layerUpdates: () -> AsyncStream<Void>?) {
        phase.withLock { phase in
            guard case .waiting(let stream) = phase else { return }
            phase = .following(
                Following(
                    requestTask: Self.startRequestTask(over: stream, reloading: registry, with: reloadAction),
                    updatesTask: layerUpdates().map(startForwardingTask(over:))))
            membership.start()
        }
    }

    /// Watches `layers` with `service`, and follows the conflict versions
    /// under their roots. It keeps the current watch when it watches the same
    /// layers, and replaces it when the layers changed, for example when a
    /// provider gives a new watchable layer. After `stop()` it does nothing.
    ///
    /// The call returns when the new watch is started, thus a change after
    /// the call gives a request.
    ///
    /// - Parameters:
    ///   - layers: The layers to watch, in layer order, or `nil` for no
    ///     watch.
    ///   - service: The dotfolder watch service of the host.
    ///   - conflictVersions: The source of the conflict versions.
    func watch(
        layers: [DotfolderStack.Layer]?, service: DotfolderWatchService,
        conflictVersions: any AgentConflictVersionSource
    ) async {
        let needsWatch = currentWatch.withLock { current -> Bool in
            if case .stopped = current { return false }
            guard current.layers != layers else { return false }
            guard layers != nil else {
                current.stopWatch(then: .idle)
                return false
            }
            return true
        }
        guard needsWatch, let layers else { return }
        let started = await startWatch(of: layers, service: service, conflictVersions: conflictVersions)
        let isInstalled = currentWatch.withLock { current -> Bool in
            // A stop, or a build that installed the same layers, came during the start.
            if case .stopped = current { return false }
            guard current.layers != layers else { return false }
            current.stopWatch(then: .watching(started))
            return true
        }
        if isInstalled {
            // After a stop that came since the install, this call does nothing.
            membership.start()
        } else {
            started.stop()
        }
    }

    /// Starts the task that calls `reload()` for each request.
    ///
    /// - Parameters:
    ///   - stream: The request stream.
    ///   - registry: The registry to reload. The task keeps a weak
    ///     reference.
    ///   - reload: The work of one request.
    /// - Returns: The task. It ends when the stream finishes, when the
    ///   registry is released, or when the task is cancelled.
    private static func startRequestTask(
        over stream: AsyncStream<Void>, reloading registry: AgentRegistry, with reload: @escaping Reload
    ) -> Task<Void, Never> {
        Task { [weak registry] in
            for await _ in stream {
                guard await reload(registry) else { return }
            }
        }
    }

    /// Reloads the registry for one request.
    ///
    /// - Parameter registry: The registry, or `nil` when it was released.
    /// - Returns: `true` when the reload ran. `false` when the registry was
    ///   released or the task was cancelled, thus the request task ends.
    static func reload(_ registry: AgentRegistry?) async -> Bool {
        guard let registry else { return false }
        do {
            try await registry.reload()
            return true
        } catch {
            return false
        }
    }

    /// Starts a task that makes a request for each value of a stream: the
    /// `layerUpdates` stream of the provider, the changes of the watched
    /// layers, or the changes of the conflict versions under the watched
    /// roots.
    ///
    /// - Parameter signals: The stream of the changes.
    /// - Returns: The task. It ends when the stream finishes or when the task
    ///   is cancelled.
    private func startForwardingTask<Signal: Sendable>(over signals: AsyncStream<Signal>) -> Task<Void, Never> {
        Task { [requests] in
            for await _ in signals {
                requests.yield()
            }
        }
    }

    /// Starts a watch of `layers` and a task over the conflict versions
    /// under their roots. Each makes a request for each change.
    ///
    /// - Parameters:
    ///   - layers: The layers to watch, in layer order.
    ///   - service: The dotfolder watch service of the host.
    ///   - conflictVersions: The source of the conflict versions.
    /// - Returns: The watch, which is started.
    private func startWatch(
        of layers: [DotfolderStack.Layer], service: DotfolderWatchService,
        conflictVersions: any AgentConflictVersionSource
    ) async -> Watch {
        let watch = await DotfolderStack(layers: layers).watch(with: service)
        // The task gets the stream, not the watch: the release of the watch then stops it.
        let changeTask = startForwardingTask(over: watch.changes)
        let conflictTask = startForwardingTask(over: conflictVersions.changes(under: layers.map(\.root)))
        return Watch(layers: layers, watch: watch, changeTask: changeTask, conflictTask: conflictTask)
    }
}
