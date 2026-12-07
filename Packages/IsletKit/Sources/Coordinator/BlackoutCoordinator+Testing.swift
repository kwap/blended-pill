// Helpers that let tests wait for the coordinator instead of sleeping.
// The app never calls them.

extension BlackoutCoordinator {
    /// Waits until no pass is scheduled, no shape change waits and no bake
    /// runs, for tests.
    func settle() async {
        while true {
            if !scheduler.isIdle {
                await scheduler.waitUntilIdle()
            } else if !shapeScheduler.isIdle {
                await shapeScheduler.waitUntilIdle()
            } else if !bakes.isIdle {
                await bakes.waitForRunningBake()
            } else {
                return
            }
        }
    }

    /// Waits until no pass is scheduled, for tests.
    ///
    /// A bake may still run, and a shape change may still wait.
    func settlePasses() async {
        await scheduler.waitUntilIdle()
    }

    /// Ends the wait for more shape changes at once, for tests.
    func endShapeWait() {
        shapeScheduler.runPendingPass()
    }
}
