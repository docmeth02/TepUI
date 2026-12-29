import Foundation
import Testing
@testable import TepAndroid
@testable import TepCore

@Suite("The title of the page that a window shows")
@MainActor
struct PageTitleTests {
    private let backend = MockBackend(autoFlush: true)

    @TepCore.Observable final class Model {
        var path: [Int] = []
        var tab = 0
        var showsSheet = false
        var isHidden = false
        var title = "Notes"
    }

    private struct Pages: View {
        let model: Model
        var body: some View {
            NavigationStack(path: Binding(get: { model.path }, set: { model.path = $0 })) {
                Text("root").navigationTitle(model.title)
                    .navigationDestination(for: Int.self) { Text("page").navigationTitle("Note \($0)") }
            }
            .sheet(isPresented: Binding(get: { model.showsSheet }, set: { model.showsSheet = $0 })) {
                NavigationStack { Text("sheet").navigationTitle("Sheet") }
            }
        }
    }

    @Test("It follows the stack and a changed title, and a sheet doesn't count")
    func stack() {
        let model = Model(), reconciler = Reconciler(backend: backend)
        reconciler.mount(Pages(model: model))
        #expect(backend.pageTitle == "Notes")
        model.path = [1]
        reconciler.flushIfNeeded()
        #expect(backend.pageTitle == "Note 1")
        model.path = [1, 2]
        reconciler.flushIfNeeded()
        #expect(backend.pageTitle == "Note 2")
        model.showsSheet = true
        reconciler.flushIfNeeded()
        #expect(backend.pageTitle == "Note 2")
        model.path = []
        reconciler.flushIfNeeded()
        #expect(backend.pageTitle == "Notes")
        model.title = "All notes"
        reconciler.flushIfNeeded()
        #expect(backend.pageTitle == "All notes")
    }

    private struct Tabs: View {
        let model: Model
        var body: some View {
            TabView(selection: Binding(get: { model.tab }, set: { model.tab = $0 })) {
                NavigationStack { Text("a").navigationTitle("First") }.tabItem { Text("A") }.tag(0)
                NavigationStack { Text("b").navigationTitle("Second") }.tabItem { Text("B") }.tag(1)
                Text("c").tabItem { Text("C") }.tag(2)
            }
        }
    }

    @Test("It is the selected tab's, also of one that was shown before, and none if that has none")
    func tabs() {
        let model = Model(), reconciler = Reconciler(backend: backend)
        reconciler.mount(Tabs(model: model))
        for (tab, title) in [(0, "First"), (1, "Second"), (0, "First"), (2, nil), (1, "Second")] as [(Int, String?)] {
            model.tab = tab
            reconciler.flushIfNeeded()
            #expect(backend.pageTitle == title)
        }
    }

    @Test("In a split view it is the detail's, else the middle column's, never the sidebar's")
    func split() {
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(NavigationSplitView {
            Text("s").navigationTitle("Sidebar")
        } content: {
            Text("m").navigationTitle("Middle")
        } detail: {
            Text("d").navigationTitle("Detail")
        })
        #expect(backend.pageTitle == "Detail")
        reconciler.mount(NavigationSplitView {
            Text("s").navigationTitle("Sidebar")
        } content: {
            Text("m").navigationTitle("Middle")
        } detail: { Text("d") })
        #expect(backend.pageTitle == "Middle")
        reconciler.mount(NavigationSplitView { Text("s").navigationTitle("Sidebar") } detail: { Text("d") })
        #expect(backend.pageTitle == nil)
    }

    private struct Layers: View {
        let model: Model
        var body: some View {
            ZStack {
                Text("a").navigationTitle("Upper").opacity(model.isHidden ? 0 : 1)
                Text("b").navigationTitle("Lower")
            }
        }
    }

    @Test("A page that can't be seen doesn't count")
    func hidden() {
        let model = Model(), reconciler = Reconciler(backend: backend)
        reconciler.mount(Layers(model: model))
        #expect(backend.pageTitle == "Upper")
        model.isHidden = true
        reconciler.flushIfNeeded()
        #expect(backend.pageTitle == "Lower")
    }

    @Test("Android gets it once for each change")
    func wire() throws {
        let compose = ComposeBackend(), model = Model()
        let reconciler = Reconciler(backend: compose)
        reconciler.mount(Pages(model: model))
        func tells() throws -> Bool { String(decoding: try compose.drainEncodedBatchJSON(), as: UTF8.self).contains("\"pageTitle\"") }
        #expect(try tells())
        model.showsSheet = true
        reconciler.flushIfNeeded()
        #expect(try !tells())
    }
}
