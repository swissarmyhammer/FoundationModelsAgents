import Synchronization

/// A count of the reload loops that are live: each ``AgentReloadLoop`` that
/// started to follow or to watch, and that no stop and no release ended.
///
/// The process has one counter, ``process``. Each loop takes ``current`` when
/// it is made, and it counts in that counter for its whole life. Tests that
/// run in parallel share the process-wide counter, thus a test that needs an
/// exact value gives its loops a counter of its own.
final class LiveReloadLoopCounter: Sendable {
    /// The counter of the process.
    static let process = LiveReloadLoopCounter()

    /// The counter of each loop that the current task makes. The default is
    /// ``process``.
    @TaskLocal static var current = LiveReloadLoopCounter.process

    /// The count of the live loops.
    private let live = Mutex(0)

    /// The count of the live loops now.
    var count: Int {
        live.withLock { $0 }
    }

    /// Makes the membership of one loop in this counter. The loop is not in
    /// the count until the membership starts.
    ///
    /// - Returns: The membership.
    func makeMembership() -> Membership {
        Membership(counter: self)
    }

    /// The membership of one loop in a counter. It adds one to the count at
    /// most one time, and removes that one at most one time.
    final class Membership: Sendable {
        /// Where the loop is in its life.
        private enum Stage {
            /// The loop did not start. It is not in the count.
            case notStarted

            /// The loop is in the count.
            case live

            /// The loop ended. It is not in the count, and no later start
            /// adds it.
            case ended
        }

        /// The counter that counts the loop.
        private let counter: LiveReloadLoopCounter

        /// Where the loop is now.
        private let stage = Mutex(Stage.notStarted)

        /// Makes the membership of a loop that did not start.
        ///
        /// - Parameter counter: The counter that counts the loop.
        fileprivate init(counter: LiveReloadLoopCounter) {
            self.counter = counter
        }

        /// Adds the loop to the count. A second call, and a call after
        /// ``end()``, do nothing.
        func start() {
            stage.withLock { stage in
                guard stage == .notStarted else { return }
                stage = .live
                counter.live.withLock { $0 += 1 }
            }
        }

        /// Removes the loop from the count, when it is in the count. A second
        /// call does nothing.
        func end() {
            stage.withLock { stage in
                if stage == .live {
                    counter.live.withLock { $0 -= 1 }
                }
                stage = .ended
            }
        }
    }
}
