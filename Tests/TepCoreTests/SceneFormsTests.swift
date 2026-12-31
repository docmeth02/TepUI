import Foundation
import Testing
@testable import TepCore

@MainActor private var sceneLog: [String] = []

private struct WatchingApp: App {
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup { Text("Main") }
            .onChange(of: phase) { old, new in sceneLog.append("\(old) to \(new)") }
            .onChange(of: phase, initial: true) { sceneLog.append("changed") }
        Window("Other", id: "other") { Text("Other") }
            .onChange(of: phase) { sceneLog.append("other") }
    }
}

private struct MenuApp: App {
    var body: some Scene {
        WindowGroup { Text("Main") }
            .commands { CommandMenu("Old") { Button("A") {} } }
            .commandsReplaced { CommandMenu("New") { Button("B") {} } }
    }
}

private struct PlainApp: App {
    var body: some Scene {
        WindowGroup { Text("Main") }
            .commands { CommandMenu("Old") { Button("A") {} } }
            .commandsRemoved()
    }
}

private struct ExtraApp: App {
    var isInserted = true

    var body: some Scene {
        WindowGroup { Text("Main") }
        MenuBarExtra("Extra", systemImage: "star", isInserted: .constant(isInserted)) { Button("C") { sceneLog.append("C") } }
    }
}

private struct LabelledExtrasApp: App {
    var body: some Scene {
        WindowGroup { Text("Main") }
        MenuBarExtra { Button("C") {} } label: { Label("Weather", systemImage: "sun.max") }
        MenuBarExtra { Slider(value: .constant(0.5)) } label: { Text("Sound") }
            .menuBarExtraStyle(.window)
    }
}

private struct Counter: View {
    @State private var count = 0
    var body: some View { Button("Count \(count)") { count += 1 } }
}

/// Its only other scene comes and goes.
struct ChangingExtraApp: App {
    @State private var isInserted: Bool

    init() { self.init(isInserted: true) }
    init(isInserted: Bool) { _isInserted = State(initialValue: isInserted) }

    var body: some Scene {
        WindowGroup { NavigationStack { VStack { Button("Switch") { isInserted.toggle() }; Counter() }.navigationTitle("Main") } }
        MenuBarExtra("Extra", systemImage: "star", isInserted: $isInserted) { Button("C") {} }
    }
}

private struct Person: Identifiable {
    let id: Int
    let name: String
}

@Suite("Forms of scenes and tables", .serialized)
@MainActor
struct SceneFormsTests {
    @Test("A scene hears of changes once, also those of windows that aren't open")
    func watching() {
        sceneLog = []
        let reconciler = Reconciler(backend: MockBackend(autoFlush: true))
        reconciler.mount(AppSceneView(WatchingApp()))
        #expect(sceneLog == ["changed"])
        sceneLog = []
        reconciler.setScenePhase(.background)
        reconciler.flushIfNeeded()
        #expect(sceneLog.sorted() == ["active to background", "changed", "other"])
        reconciler.unmount()
    }

    private func menus<A: App>(of app: A) -> [String] {
        var collected = _CollectedScenes()
        app.body._collectAllScenes(into: &collected)
        #expect(collected.primaryView != nil)
        return collected.primaryCommandMenus.map(\.title)
    }

    @Test("A menu bar extra is a menu of the app while it is inserted, and its buttons act")
    func menuBarExtra() throws {
        sceneLog = []
        #expect(menus(of: ExtraApp()) == ["Extra"] && menus(of: ExtraApp(isInserted: false)).isEmpty)
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(AppSceneView(ExtraApp()))
        defer { reconciler.unmount() }
        let menu = try #require(backend.findWidgets { $0.descriptor.kind == .menu && $0.descriptor.properties.title == "Extra" }.first)
        #expect(menu.descriptor.properties.isCommandMenu == true && menu.descriptor.properties.menuBarExtra?.opensWindow == false)
        backend.tap(try #require(backend.findWidgets { $0.descriptor.properties.title == "C" }.first).handle)
        #expect(sceneLog == ["C"])
    }

    @Test("What is in a window stays when the last menu goes or the first comes", arguments: [true, false])
    func lastMenu(isInserted: Bool) throws {
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(AppSceneView(ChangingExtraApp(isInserted: isInserted)))
        defer { reconciler.unmount() }
        func button(_ title: String) throws -> WidgetHandle { try #require(backend.findWidgets { $0.descriptor.properties.title == title }.first).handle }
        func hasMenu() -> Bool { !backend.findWidgets { $0.descriptor.properties.isCommandMenu == true }.isEmpty }
        backend.tap(try button("Count 0"))
        for now in [!isInserted, isInserted] {
            backend.tap(try button("Switch"))
            reconciler.flushIfNeeded()
            #expect(hasMenu() == now)
            _ = try button("Count 1")
        }
    }

    @Test("A menu bar extra goes and comes back as the app says")
    func changingMenuBarExtra() throws {
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(AppSceneView(ChangingExtraApp()))
        defer { reconciler.unmount() }
        func menus() -> [String?] { backend.findWidgets { $0.descriptor.properties.isCommandMenu == true }.map(\.descriptor.properties.title) }
        func press() throws { backend.tap(try #require(backend.findWidgets { $0.descriptor.properties.title == "Switch" }.first).handle) }
        let before = menus()
        #expect(before.contains("Extra"))
        try press()
        #expect(!menus().contains("Extra"))
        try press()
        #expect(menus() == before)
    }

    @Test("A menu bar extra has the title of its label, and one with views of any kind opens them in a window", .ownWindows)
    func labelledExtras() throws {
        #expect(menus(of: LabelledExtrasApp()) == ["Weather", "Sound"])
        let manager = TepPlatformWindowManager.shared, opened = manager.onOpenScene
        defer { manager.onOpenScene = opened }
        var ids: [String] = []
        manager.onOpenScene = { id, _, _ in ids.append(id); return true }
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(AppSceneView(LabelledExtrasApp()))
        defer { reconciler.unmount() }
        #expect(backend.findWidgets { $0.descriptor.kind == .slider }.isEmpty)
        let item = try #require(backend.findWidgets { $0.descriptor.kind == .button && $0.descriptor.properties.title == "Sound" }.first)
        backend.tap(item.handle)
        #expect(ids == ["menubar-extra-Sound"])
    }

    @Test("Commands are left out or replaced")
    func commands() {
        #expect(menus(of: MenuApp()) == ["New"])
        #expect(menus(of: PlainApp()).isEmpty)
        #expect(menus(of: ExtraApp(isInserted: true)) == ["Extra"])
        #expect(menus(of: ExtraApp(isInserted: false)).isEmpty)
    }

    @Test("A column of text sorts as the comparator says")
    func columns() throws {
        let column = TableColumn<Person>("Name", value: \.name, comparator: .localizedStandard)
        let two = Person(id: 1, name: "file 2"), ten = Person(id: 2, name: "file 10")
        let order = try #require(column.keyPathComparator)
        #expect(order.compare(two, ten) == .orderedAscending)
        let plain = try #require(TableColumn<Person>(Text("Name"), value: \.name).keyPathComparator)
        #expect(plain.compare(two, ten) == .orderedAscending, "as in Finder, unless told otherwise")
        let lexical = try #require(TableColumn<Person>("Name", value: \.name, comparator: .lexical).keyPathComparator)
        #expect(lexical.compare(two, ten) == .orderedDescending)
    }
}
