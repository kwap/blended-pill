import Foundation
import Observation
import Testing

@testable import Settings

/// A new install changes nothing until the user turns the effect on in the
/// first-run window, and the window shows once.
@MainActor
@Suite("First run")
struct FirstRunTests {
    @Test("A new install starts with the effect off and the first-run window pending")
    func newInstall() {
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: FakeBookmarks())

        #expect(!model.preferences.isEnabled)
        #expect(model.isFirstRun)
    }

    @Test("Turning on in the first-run window turns the effect on and ends the first run, for good")
    func turnOn() {
        let store = InMemoryKeyValueStore()
        let model = PreferencesModel(store: store, bookmarks: FakeBookmarks())

        model.finishFirstRun(turningOn: true)

        #expect(model.preferences.isEnabled)
        #expect(!model.isFirstRun)
        let relaunched = PreferencesModel(store: store, bookmarks: FakeBookmarks())
        #expect(relaunched.preferences.isEnabled)
        #expect(!relaunched.isFirstRun)
    }

    @Test("Not now ends the first run and leaves the effect off, without storing the switch")
    func notNow() {
        let store = InMemoryKeyValueStore()
        let model = PreferencesModel(store: store, bookmarks: FakeBookmarks())

        model.finishFirstRun(turningOn: false)

        #expect(!model.preferences.isEnabled)
        #expect(!model.isFirstRun)
        #expect(store.object(forKey: PreferenceKey.isEnabled) == nil)
        #expect(!PreferencesModel(store: store, bookmarks: FakeBookmarks()).isFirstRun)
    }

    @Test("Not now keeps an effect the user turned on from the menu meanwhile")
    func notNowKeepsMenuChoice() {
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: FakeBookmarks())
        model.preferences.isEnabled = true

        model.finishFirstRun(turningOn: false)

        #expect(model.preferences.isEnabled)
        #expect(!model.isFirstRun)
    }

    @Test("Turning on writes both values in one change, so the coordinator runs one pass")
    func oneChange() {
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: FakeBookmarks())
        let changes = Counter()
        observe(model, counting: changes)

        model.finishFirstRun(turningOn: true)
        #expect(changes.value == 1)

        // Finishing again, for example when the window closes after the
        // button, changes nothing.
        observe(model, counting: changes)
        model.finishFirstRun(turningOn: false)
        #expect(changes.value == 1)
    }

    private func observe(_ model: PreferencesModel, counting changes: Counter) {
        withObservationTracking {
            _ = model.preferences
        } onChange: {
            changes.increment()
        }
    }
}
