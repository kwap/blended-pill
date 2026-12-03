import AppKit

/// A system change the coordinator reacts to.
///
/// There is no public notification for a wallpaper change (ADR 0007). A new
/// wallpaper is noticed at the next of these events, or when the app
/// reports a new menu bar text color.
public enum SystemEvent: Sendable, Equatable, CaseIterable {
    /// Screens were added, removed, moved or rescaled
    /// (`NSApplication.didChangeScreenParametersNotification`).
    case screenParametersChanged
    /// Another Space became visible (`NSWorkspace.activeSpaceDidChangeNotification`).
    case activeSpaceChanged
    /// The Mac woke from sleep (`NSWorkspace.didWakeNotification`).
    case systemDidWake
    /// The screens woke (`NSWorkspace.screensDidWakeNotification`).
    case screensDidWake
    /// The app's effective appearance changed, for example Light to Dark
    /// (key-value observation of `NSApplication.effectiveAppearance`).
    case appearanceChanged
    /// The user's login session became active again after fast user
    /// switching (`NSWorkspace.sessionDidBecomeActiveNotification`).
    case sessionDidBecomeActive
    /// Another user's session took the screen
    /// (`NSWorkspace.sessionDidResignActiveNotification`).
    case sessionDidResignActive
}

/// Delivers ``SystemEvent``s.
///
/// The live implementation is ``SystemEventObserver``; tests send events
/// by hand.
@MainActor
public protocol SystemEventSource: AnyObject {
    /// Starts delivering events to `handler`, on the main actor.
    ///
    /// - Parameter handler: Called once per event.
    func start(_ handler: @escaping @MainActor @Sendable (SystemEvent) -> Void)

    /// Stops delivering events.
    func stop()
}

/// The live events.
///
/// They come from documented AppKit notifications and key-value
/// observation only: no private notification names, no timers.
@MainActor
public final class SystemEventObserver: SystemEventSource {
    private var tokens: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    private var appearance: NSKeyValueObservation?

    /// Creates an observer that is not started.
    public init() {}

    isolated deinit {
        stop()
    }

    /// Starts observing.
    ///
    /// Calling it again replaces the handler.
    ///
    /// Call it once `NSApplication` exists, for example in
    /// `applicationDidFinishLaunching(_:)`.
    ///
    /// - Parameter handler: Called on the main actor for each event.
    public func start(_ handler: @escaping @MainActor @Sendable (SystemEvent) -> Void) {
        stop()
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) {
            handler(.screenParametersChanged)
        }
        let workspace = NSWorkspace.shared.notificationCenter
        let workspaceEvents: [(Notification.Name, SystemEvent)] = [
            (NSWorkspace.activeSpaceDidChangeNotification, .activeSpaceChanged),
            (NSWorkspace.didWakeNotification, .systemDidWake),
            (NSWorkspace.screensDidWakeNotification, .screensDidWake),
            (NSWorkspace.sessionDidBecomeActiveNotification, .sessionDidBecomeActive),
            (NSWorkspace.sessionDidResignActiveNotification, .sessionDidResignActive),
        ]
        for (name, event) in workspaceEvents {
            observe(workspace, name) { handler(event) }
        }
        appearance = NSApplication.shared.observe(\.effectiveAppearance, options: [.new]) { _, _ in
            // AppKit changes the appearance on the main thread.
            MainActor.assumeIsolated { handler(.appearanceChanged) }
        }
    }

    /// Stops observing.
    public func stop() {
        for (center, token) in tokens {
            center.removeObserver(token)
        }
        tokens.removeAll()
        appearance?.invalidate()
        appearance = nil
    }

    private func observe(
        _ center: NotificationCenter,
        _ name: Notification.Name,
        _ action: @escaping @MainActor @Sendable () -> Void
    ) {
        // The main queue delivers on the main thread, so the main actor's
        // executor is current.
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { action() }
        }
        tokens.append((center, token))
    }
}
