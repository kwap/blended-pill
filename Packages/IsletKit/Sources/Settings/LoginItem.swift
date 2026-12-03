import Foundation
import Observation
import ServiceManagement

/// Whether the app opens at login, as macOS reports it.
///
/// macOS keeps this state, not the app's preferences, so it cannot drift
/// from what System Settings shows.
public enum LoginItemStatus: Sendable, Equatable, CaseIterable {
    /// Not registered: the app does not open at login. The state of a new
    /// install.
    case notRegistered
    /// Registered and allowed: the app opens at login.
    case enabled
    /// Registered, but the user has to allow it in System Settings, in the
    /// Login Items settings.
    case requiresApproval
    /// macOS cannot find the app's login item. Registering may still work.
    case notFound
}

/// The system calls behind "open at login".
///
/// The live implementation is ``SystemLoginItem``; tests use a fake.
@MainActor
public protocol LoginItemService: AnyObject {
    /// The status macOS reports now.
    var status: LoginItemStatus { get }

    /// Asks macOS to open the app at login.
    ///
    /// - Throws: The system's error, for example when the user turned the
    ///   app off in the Login Items settings.
    func register() throws

    /// Asks macOS to stop opening the app at login.
    ///
    /// - Throws: The system's error.
    func unregister() throws

    /// Opens the Login Items settings in System Settings.
    func openSystemSettings()
}

/// "Open at login" for the running app, through `SMAppService.mainApp`.
///
/// Reading ``status`` changes nothing. Only ``register()`` and
/// ``unregister()`` do, and ``LoginItemModel`` calls them only when the user
/// flips the switch.
@MainActor
public final class SystemLoginItem: LoginItemService {
    /// Creates the live service.
    public init() {}

    /// The status macOS reports now for the main app.
    public var status: LoginItemStatus {
        LoginItemStatus(SMAppService.mainApp.status)
    }

    /// Registers the main app to open at login.
    ///
    /// - Throws: The error from `SMAppService.register()`.
    public func register() throws {
        try SMAppService.mainApp.register()
    }

    /// Unregisters the main app from opening at login.
    ///
    /// - Throws: The error from `SMAppService.unregister()`.
    public func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

    /// Opens the Login Items settings
    /// (`SMAppService.openSystemSettingsLoginItems()`).
    public func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

extension LoginItemStatus {
    /// The status for the one `SMAppService` reports.
    ///
    /// A status a later macOS adds counts as ``notFound``: the switch shows
    /// off, and turning it on asks macOS again.
    ///
    /// - Parameter status: The system's status.
    public init(_ status: SMAppService.Status) {
        switch status {
        case .notRegistered:
            self = .notRegistered
        case .enabled:
            self = .enabled
        case .requiresApproval:
            self = .requiresApproval
        case .notFound:
            self = .notFound
        @unknown default:
            self = .notFound
        }
    }
}

/// The "Open at login" switch, for the Settings and first-run windows.
///
/// It reads the status from macOS when created and on ``refresh()``, and
/// changes it only in ``setOn(_:)``, which the app calls when the user
/// flips the switch. It never registers the app on its own. Call
/// ``refresh()`` when a window that shows the switch appears and when the
/// app becomes active, because the user can change the setting in System
/// Settings and macOS sends no notification.
@MainActor
@Observable
public final class LoginItemModel {
    /// The status macOS reported last.
    public private(set) var status: LoginItemStatus
    /// The system's description of the last change that failed, in its own
    /// words, or `nil`.
    ///
    /// Cleared by the next change, and when the status changes.
    public private(set) var failure: String?

    @ObservationIgnored private let service: any LoginItemService

    /// Reads the current status; registers nothing.
    ///
    /// - Parameter service: The system calls, ``SystemLoginItem`` in the app.
    public init(service: any LoginItemService) {
        self.service = service
        status = service.status
    }

    /// Whether the switch shows on: the user asked to open at login.
    ///
    /// Also on while macOS waits for the user's approval, because the
    /// request stands; ``needsApproval`` says what is missing.
    public var isOn: Bool {
        status == .enabled || status == .requiresApproval
    }

    /// Whether macOS waits for the user to allow the app.
    ///
    /// Offer ``openSystemSettings()`` then: the Login Items settings.
    public var needsApproval: Bool {
        status == .requiresApproval
    }

    /// Reads the status again, for example after the user returns from
    /// System Settings.
    ///
    /// A new status clears ``failure``, which described the old one.
    public func refresh() {
        let new = service.status
        guard new != status else {
            return
        }
        status = new
        failure = nil
    }

    /// Turns opening at login on or off, as the user asked.
    ///
    /// Does nothing when the switch already shows that value. A failure
    /// goes to ``failure`` and the status is read again, so the switch
    /// shows what macOS did. When macOS waits for approval after turning
    /// on, that is not a failure: ``needsApproval`` covers it.
    ///
    /// - Parameter wanted: `true` to open at login.
    public func setOn(_ wanted: Bool) {
        guard wanted != isOn else {
            return
        }
        failure = nil
        do {
            if wanted {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            failure = error.localizedDescription
        }
        status = service.status
        if wanted && needsApproval {
            failure = nil
        }
    }

    /// Opens the Login Items settings in System Settings.
    public func openSystemSettings() {
        service.openSystemSettings()
    }
}
