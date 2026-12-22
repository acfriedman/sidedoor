#if targetEnvironment(simulator) || os(macOS)
    import Foundation

    /// The app's main queue, where screens hear about data and redraw.
    @MainActor enum MainQueue {
        /// Waits until the main run loop has slept for 10 milliseconds, or for a second in an app that never rests.
        ///
        /// By then the loop has run every block queued so far, and every block those blocks queued, and has handed
        /// the redrawn screen to the system. The sleep is shorter than a frame, so an animation that wakes the loop
        /// for each frame doesn't hold up the answer.
        static func settle() async {
            await withCheckedContinuation { continuation in
                let wait = Wait(continuation)
                let timer = CFRunLoopTimerCreateWithHandler(nil, soon(), 0, 0, 0) { _ in
                    MainActor.assumeIsolated { wait.end() }
                }
                // The loop also announces a sleep with blocks still queued, and wakes at once. Putting the timer off
                // at each announcement means the timer fires only in a sleep that lasts.
                let observer = CFRunLoopObserverCreateWithHandler(
                    nil,
                    CFRunLoopActivity.beforeWaiting.rawValue,
                    true,
                    .max
                ) { _, _ in CFRunLoopTimerSetNextFireDate(timer, soon()) }
                CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
                CFRunLoopAddTimer(CFRunLoopGetMain(), timer, .commonModes)
                wait.cleanUp = {
                    CFRunLoopObserverInvalidate(observer)
                    CFRunLoopTimerInvalidate(timer)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { wait.end() }
            }
        }

        /// When a sleep that starts now has lasted long enough.
        ///
        /// - Returns: The time, 10 milliseconds away.
        private nonisolated static func soon() -> CFAbsoluteTime {
            CFAbsoluteTimeGetCurrent() + 0.01
        }
    }

    /// A wait that ends once, whichever of its two endings comes first.
    @MainActor private final class Wait {
        /// Stops watching the run loop.
        var cleanUp: () -> Void = {}
        /// Resumes the waiter, or `nil` once the wait is over.
        private var continuation: CheckedContinuation<Void, Never>?

        /// Creates a wait.
        ///
        /// - Parameter continuation: Resumes the waiter.
        init(_ continuation: CheckedContinuation<Void, Never>) {
            self.continuation = continuation
        }

        /// Ends the wait, or does nothing when the wait is over.
        func end() {
            cleanUp()
            cleanUp = {}
            continuation?.resume()
            continuation = nil
        }
    }
#endif
