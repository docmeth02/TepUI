import Foundation
@testable import TepCore
import Testing

@Suite("UserDefaults-backed AppStorage")
@MainActor
struct UserDefaultsPreferencesStoreTests {
    private struct Counter: View {
        @AppStorage("tep.tests.count") private var count = 0
        var body: some View {
            Button("Count \(count)") { count += 1 }
        }
    }

    @Test("@AppStorage defaults to UserDefaults, which persists values across views and launches")
    func appStorageDefaultsToUserDefaults() throws {
        #expect(EnvironmentValues().preferencesStore === UserDefaultsPreferencesStore.standard)

        let suite = "tep.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsPreferencesStore(defaults)
        #expect(store.integer(forKey: "tep.tests.count") == nil)

        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Counter().environment(\.preferencesStore, store))
        let button = try #require(backend.findWidgets(where: { $0.descriptor.properties.title == "Count 0" }).first)
        backend.tap(button.handle)
        reconciler.flushIfNeeded()

        #expect(defaults.integer(forKey: "tep.tests.count") == 1)
        // A later launch reads it back through a fresh store over the same defaults.
        let relaunch = MockBackend()
        let reconciler2 = Reconciler(backend: relaunch)
        reconciler2.mount(Counter().environment(\.preferencesStore, UserDefaultsPreferencesStore(defaults)))
        #expect(relaunch.findWidgets(where: { $0.descriptor.properties.title == "Count 1" }).count == 1)

        store.removeValue(forKey: "tep.tests.count")
        #expect(store.integer(forKey: "tep.tests.count") == nil)
    }

    #if !canImport(Darwin)
    @Test("Saving after an event leaves the main thread alone, as each task on it wakes the window, which saves again")
    func savesOffTheMainThread() {
        let delay = TepDefaultsPersistence.delay
        TepDefaultsPersistence.delay = .milliseconds(5)
        defer { TepDefaultsPersistence.delay = delay }
        // One from another test may still wait for the usual time.
        let end = Date.now + 2
        while TepDefaultsPersistence.isSavingSoon, Date.now < end { Thread.sleep(forTimeInterval: 0.01) }
        TepDefaultsPersistence.saveSoon()
        #expect(TepDefaultsPersistence.isSavingSoon)
        let last = Date.now + 2
        while TepDefaultsPersistence.isSavingSoon, Date.now < last { Thread.sleep(forTimeInterval: 0.01) }
        #expect(!TepDefaultsPersistence.isSavingSoon)
    }

    @Test("A host's own save wakes the window, and that doesn't ask for the next one")
    func ownSaveEnds() async throws {
        let (delay, wakeTime, saveAll) = (TepDefaultsPersistence.delay, TepDefaultsPersistence.wakeTime, TepDefaultsPersistence.saveAll)
        defer { (TepDefaultsPersistence.delay, TepDefaultsPersistence.wakeTime, TepDefaultsPersistence.saveAll) = (delay, wakeTime, saveAll) }
        (TepDefaultsPersistence.delay, TepDefaultsPersistence.wakeTime) = (.milliseconds(5), .seconds(60))
        TepDefaultsPersistence.saveAll = {}
        func asksForSave() -> Bool {
            TepDefaultsPersistence.saveSoon()
            return TepDefaultsPersistence.isSavingSoon
        }
        #expect(asksForSave())
        let end = Date.now + 60 // The save is a task of its own, which can wait long for its turn on a busy machine.
        while asksForSave(), Date.now < end { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!asksForSave())
        TepDefaultsPersistence.wakeTime = .zero
        #expect(asksForSave(), "a later event is saved")
    }
    #endif

    private enum Mode: String { case light, dark }

    private struct Group: View {
        @AppStorage private var count: Int
        @AppStorage private var mode: Mode
        @AppStorage private var blob: Data
        @AppStorage private var date: Date?
        @AppStorage("inherited") private var inherited = "none"

        init(_ defaults: UserDefaults) {
            _count = AppStorage(wrappedValue: 0, "count", store: defaults)
            _mode = AppStorage(wrappedValue: .light, "mode", store: defaults)
            _blob = AppStorage(wrappedValue: Data(), "blob", store: defaults)
            _date = AppStorage("date", store: defaults)
        }

        var body: some View {
            let time = "\(date?.timeIntervalSince1970 ?? 0)" // not written as the Mac's language writes numbers
            return Button("\(count) \(mode.rawValue) \(blob.count) \(time) \(inherited)") {
                count += 1
                mode = .dark
                blob = Data([1, 2, 3])
                date = Date(timeIntervalSince1970: 5)
                inherited = "set"
            }
        }
    }

    private struct Reader: View {
        @AppStorage("direct") private var value = "none"
        let round: Int
        var body: some View { Text("read \(value)") }
    }

    private struct Writer: View {
        let defaults: UserDefaults
        @State private var round = 0
        var body: some View {
            VStack {
                Reader(round: round)
                Button("Write") { defaults.set("written", forKey: "direct") }
                Button("Remove") { defaults.removeObject(forKey: "direct") }
                Button("Again") { round += 1 }
            }
        }
    }

    @Test("@AppStorage follows what an app writes to UserDefaults itself")
    func directWrites() throws {
        let suite = "tep.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Writer(defaults: defaults).defaultAppStorage(defaults))
        defer { reconciler.unmount() }
        func press(_ title: String) throws {
            backend.tap(try #require(backend.findWidgets(where: { $0.descriptor.properties.title == title }).first).handle)
            reconciler.flushIfNeeded()
        }
        func text() -> String? { backend.findWidgets(where: { $0.descriptor.kind == .text }).first?.descriptor.properties.text }
        #expect(text() == "read none")
        try press("Write")
        #expect(text() == "read written")
        // Also after the view was made anew by the one around it.
        try press("Again")
        try press("Remove")
        #expect(text() == "read none")
        // Outside an event it is seen at the next update.
        defaults.set("later", forKey: "direct")
        reconciler.flushIfNeeded()
        #expect(text() == "read later")
    }

    @Test("@AppStorage takes UserDefaults, as in SwiftUI, and views with the same ones see each other's changes")
    func appStorageWithDefaults() throws {
        let suite = "tep.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(VStack { Group(defaults); Group(defaults) }.defaultAppStorage(defaults))
        func buttons() -> [WidgetHandle] {
            backend.findWidgets(where: { $0.descriptor.kind == .button }).map(\.handle)
        }
        func titles() -> [String?] {
            backend.findWidgets(where: { $0.descriptor.kind == .button }).map(\.descriptor.properties.title)
        }
        #expect(titles() == ["0 light 0 0.0 none", "0 light 0 0.0 none"])
        backend.tap(try #require(buttons().first))
        reconciler.flushIfNeeded()

        #expect(titles() == ["1 dark 3 5.0 set", "1 dark 3 5.0 set"])
        #expect(defaults.data(forKey: "blob") == Data([1, 2, 3]) && defaults.string(forKey: "inherited") == "set")
        #expect(UserDefaults.standard.object(forKey: "inherited") == nil)
    }
}
