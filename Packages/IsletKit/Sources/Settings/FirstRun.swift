extension PreferencesModel {
    /// Whether the first-run window should show: the user has not finished
    /// it yet.
    ///
    /// The effect is off on a first run (``Preferences/isEnabled`` defaults
    /// to `false`), so nothing on screen changes until the user turns it
    /// on. See ADR 0009.
    public var isFirstRun: Bool {
        !preferences.hasCompletedFirstRun
    }

    /// Ends the first run, turning the effect on if the user asked for it.
    ///
    /// Not turning it on never turns it off: the user may have turned the
    /// effect on from the menu while the first-run window was open. Both
    /// changes are written at once, so the coordinator sees one change.
    /// Calling it again with nothing new changes nothing.
    ///
    /// - Parameter turnOn: Whether the user confirmed turning the effect on.
    public func finishFirstRun(turningOn turnOn: Bool) {
        var finished = preferences
        finished.hasCompletedFirstRun = true
        if turnOn {
            finished.isEnabled = true
        }
        guard finished != preferences else {
            return
        }
        preferences = finished
    }
}
