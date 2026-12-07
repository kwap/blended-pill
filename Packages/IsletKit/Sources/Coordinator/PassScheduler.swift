/// Runs one pass for a burst of requests.
///
/// After a request it waits until no further request came in for one
/// delay, at most ``maxRounds`` times so a steady stream cannot starve the
/// pass, then calls ``perform``. The wait is a one-shot sleep after a
/// request, not a repeating timer: without requests nothing runs. A zero
/// delay waits for the main actor's next turn instead, which still merges
/// requests made in the same turn.
@MainActor
final class PassScheduler {
    /// The most rounds of the delay one pass waits.
    static let maxRounds = 5

    /// Called on the main actor when a pass is due.
    var perform: (() -> Void)?

    private let delay: Duration
    private var task: Task<Void, Never>?
    private var requests = 0
    private var isStopped = false

    /// Creates a scheduler.
    ///
    /// - Parameter delay: How long to wait for more requests.
    init(delay: Duration) {
        self.delay = delay
    }

    /// Asks for a pass soon.
    ///
    /// Requests until the pass starts share it.
    func request() {
        guard !isStopped else {
            return
        }
        requests += 1
        guard task == nil else {
            return
        }
        task = Task { [weak self] in
            await self?.waitForQuiet()
        }
    }

    /// Drops a pending pass and ignores later requests.
    func stop() {
        isStopped = true
        task?.cancel()
        task = nil
    }

    /// Ends the wait of a pending pass and runs it now, for tests.
    ///
    /// Does nothing when no pass is pending.
    func runPendingPass() {
        guard let pending = task else {
            return
        }
        pending.cancel()
        task = nil
        perform?()
    }

    /// Waits until no pass is pending, for tests.
    func waitUntilIdle() async {
        while let task {
            await task.value
        }
    }

    /// Whether a pass is pending.
    var isIdle: Bool { task == nil }

    private func waitForQuiet() async {
        for _ in 0..<Self.maxRounds {
            let seen = requests
            if delay > .zero {
                try? await Task.sleep(for: delay)
            } else {
                await Task.yield()
            }
            if Task.isCancelled {
                return
            }
            if requests == seen {
                break
            }
        }
        // Cleared first, so a request made during the pass schedules another.
        task = nil
        perform?()
    }
}
