import Foundation
import ServiceManagement
import Testing

@testable import Settings

/// The "Open at login" switch shows what macOS reports, changes the login
/// item only when the user flips it, and says what to do when macOS waits
/// for approval.
@MainActor
@Suite("Open at login")
struct LoginItemTests {
    @Test(
        "The switch shows macOS's status; reading it never registers or unregisters",
        arguments: [
            (LoginItemStatus.notRegistered, isOn: false, needsApproval: false),
            (.enabled, isOn: true, needsApproval: false),
            (.requiresApproval, isOn: true, needsApproval: true),
            (.notFound, isOn: false, needsApproval: false),
        ])
    func showsStatus(status: LoginItemStatus, isOn: Bool, needsApproval: Bool) {
        let service = FakeLoginItem(status: status)

        let model = LoginItemModel(service: service)
        model.refresh()

        #expect(model.status == status)
        #expect(model.isOn == isOn)
        #expect(model.needsApproval == needsApproval)
        #expect(model.failure == nil)
        #expect(service.calls.isEmpty)
    }

    @Test("Turning it on registers once; turning it on again does nothing")
    func turnOn() {
        let service = FakeLoginItem(status: .notRegistered)
        let model = LoginItemModel(service: service)

        model.setOn(true)
        model.setOn(true)

        #expect(service.calls == [.register])
        #expect(model.status == .enabled)
        #expect(model.isOn)
    }

    @Test("Turning it off unregisters, also while macOS waits for approval")
    func turnOff() {
        let service = FakeLoginItem(status: .requiresApproval)
        let model = LoginItemModel(service: service)

        model.setOn(false)
        model.setOn(false)

        #expect(service.calls == [.unregister])
        #expect(model.status == .notRegistered)
        #expect(!model.isOn)
    }

    @Test("When macOS asks for approval, the switch stays on with the hint, not an error")
    func approval() {
        let service = FakeLoginItem(status: .notRegistered)
        service.next = .fail(FakeLoginItem.Failure(description: "Operation not permitted"), leaving: .requiresApproval)
        let model = LoginItemModel(service: service)

        model.setOn(true)

        #expect(model.isOn)
        #expect(model.needsApproval)
        #expect(model.failure == nil)

        model.openSystemSettings()
        #expect(service.calls == [.register, .openSystemSettings])
    }

    @Test("A change that fails shows the system's reason, and the switch shows what macOS did")
    func failure() {
        let service = FakeLoginItem(status: .notRegistered)
        service.next = .fail(FakeLoginItem.Failure(description: "The app is not in a valid location"), leaving: nil)
        let model = LoginItemModel(service: service)

        model.setOn(true)

        #expect(!model.isOn)
        #expect(model.failure == "The app is not in a valid location")
    }

    @Test("A change made in System Settings shows after a refresh and clears an old failure")
    func externalChange() {
        let service = FakeLoginItem(status: .notRegistered)
        service.next = .fail(FakeLoginItem.Failure(description: "Try again"), leaving: nil)
        let model = LoginItemModel(service: service)
        model.setOn(true)
        #expect(model.failure != nil)

        model.refresh()
        #expect(model.failure != nil)  // nothing changed yet

        service.status = .enabled  // the user turned it on in System Settings
        model.refresh()

        #expect(model.isOn)
        #expect(model.failure == nil)
        #expect(service.calls == [.register])
    }

    @Test("Every SMAppService status maps to the matching one")
    func mapsSystemStatus() {
        #expect(LoginItemStatus(SMAppService.Status.notRegistered) == .notRegistered)
        #expect(LoginItemStatus(SMAppService.Status.enabled) == .enabled)
        #expect(LoginItemStatus(SMAppService.Status.requiresApproval) == .requiresApproval)
        #expect(LoginItemStatus(SMAppService.Status.notFound) == .notFound)
    }
}

/// Stands in for `SMAppService.mainApp` and records the calls that change
/// something.
@MainActor
final class FakeLoginItem: LoginItemService {
    /// A call that changes the login item or opens System Settings.
    enum Call: Equatable {
        case register
        case unregister
        case openSystemSettings
    }

    /// What the next register or unregister does.
    enum Outcome {
        /// Succeeds: registering enables, unregistering removes.
        case succeed
        /// Throws, and leaves the status at the given one, or unchanged.
        case fail(Failure, leaving: LoginItemStatus?)
    }

    /// A system error with a fixed description.
    struct Failure: LocalizedError {
        let description: String
        var errorDescription: String? { description }
    }

    var status: LoginItemStatus
    var next = Outcome.succeed
    private(set) var calls: [Call] = []

    init(status: LoginItemStatus) {
        self.status = status
    }

    func register() throws {
        calls.append(.register)
        try perform(succeeding: .enabled)
    }

    func unregister() throws {
        calls.append(.unregister)
        try perform(succeeding: .notRegistered)
    }

    func openSystemSettings() {
        calls.append(.openSystemSettings)
    }

    private func perform(succeeding result: LoginItemStatus) throws {
        let outcome = next
        next = .succeed
        switch outcome {
        case .succeed:
            status = result
        case .fail(let failure, let leaving):
            status = leaving ?? status
            throw failure
        }
    }
}
