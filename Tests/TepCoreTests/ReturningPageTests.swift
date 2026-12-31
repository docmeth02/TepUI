import Testing
@testable import TepCore

@Suite("A page that comes back")
@MainActor
struct ReturningPageTests {
    @MainActor
    private final class Log {
        static let shared = Log()
        var lines: [String] = []
    }

    private struct Row: View {
        let number: Int
        var body: some View { HStack { Text(verbatim: "Row \(number)"); Text("more") } }
    }

    private struct Tabs: View {
        let log: Log
        @State private var tab = 0

        var body: some View {
            TabView(selection: $tab) {
                Text("first").tabItem { Text("First") }.tag(0)
                VStack {
                    ForEach(0..<50, id: \.self) { Row(number: $0) }
                    ForEach(0..<2, id: \.self) { number in
                        // Captures nothing, so that the rows are kept.
                        Row(number: number).onAppear { Log.shared.lines.append("row \(number)") }
                    }
                    Text("goes").onDisappear { log.lines.append("gone") }
                    Text("works").task { log.lines.append("task") }
                }
                .tabItem { Text("Second") }.tag(1)
            }
        }
    }

    @Test("What is in it appears again, and only that is evaluated")
    func appears() async throws {
        let log = Log.shared, backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(Tabs(log: log))
        let tabs = try #require(backend.findFirst(kind: .tabView)).handle
        func show(_ tab: Int) async throws -> UInt64 {
            let before = reconciler.evaluationCount
            backend.selectOption(tabs, index: tab)
            for _ in 0..<20 { await Task.yield() }
            defer { log.lines = [] }
            #expect(log.lines.sorted() == (tab == 1 ? ["row 0", "row 1", "task"] : ["gone"]))
            return reconciler.evaluationCount - before
        }
        let first = try await show(1)
        _ = try await show(0)
        let second = try await show(1)
        _ = try await show(0)
        let third = try await show(1)
        #expect(first > 50 && second < 20 && third < 20, "\(first), \(second), \(third)")
    }

    private struct StatefulPage: View {
        let name: String
        @State private var taps = 0
        var body: some View {
            Button("\(name): \(taps)") { taps += 1 }
        }
    }

    private struct DynamicTabs: View {
        @State private var selected = 0
        @State private var showMiddle = true

        var body: some View {
            VStack {
                Button("Toggle Middle") { showMiddle.toggle() }
                TabView(selection: $selected) {
                    StatefulPage(name: "One").tabItem { Text("One") }.tag(0)
                    if showMiddle {
                        StatefulPage(name: "Two").tabItem { Text("Two") }.tag(1)
                    }
                    StatefulPage(name: "Three").tabItem { Text("Three") }.tag(2)
                }
            }
        }
    }

    @Test("Visited tabs keep live widgets across switches and destroy removed tabs cleanly")
    func visitedTabsPreservedAndRemovedTabsDestroyed() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(DynamicTabs())

        let tabs = try #require(backend.findFirst(kind: .tabView)).handle

        // Visit tab 0 and mutate its state
        let btn0 = try #require(backend.findWidgets { $0.descriptor.properties.title == "One: 0" }.first).handle
        backend.tap(btn0)
        reconciler.flushIfNeeded()
        #expect(backend.findWidgets { $0.descriptor.properties.title == "One: 1" }.count == 1)

        // Visit tab 1 ("Two") and mutate its state
        backend.selectOption(tabs, index: 1)
        reconciler.flushIfNeeded()
        let btn1 = try #require(backend.findWidgets { $0.descriptor.properties.title == "Two: 0" }.first).handle
        backend.tap(btn1)
        reconciler.flushIfNeeded()
        #expect(backend.findWidgets { $0.descriptor.properties.title == "Two: 1" }.count == 1)

        // Tab 0's widget stays alive in backend.widgets (not destroyed on switch)
        #expect(backend.widgets[btn0] != nil)

        // Switch to tab 2 ("Three"): both tab 0 and tab 1 remain alive in backend.widgets
        backend.selectOption(tabs, index: 2)
        reconciler.flushIfNeeded()
        #expect(backend.widgets[btn0] != nil)
        #expect(backend.widgets[btn1] != nil)

        // Dynamically remove middle tab while on tab 2: tab 1's widget MUST be destroyed
        let toggle = try #require(backend.findWidgets { $0.descriptor.properties.title == "Toggle Middle" }.first).handle
        backend.tap(toggle)
        reconciler.flushIfNeeded()
        #expect(backend.widgets[btn1] == nil)
        #expect(backend.widgets[btn0] != nil)

        // Switch back to tab 0: state and widget handle are preserved
        backend.selectOption(tabs, index: 0)
        reconciler.flushIfNeeded()
        let returnedBtn0 = try #require(backend.findWidgets { $0.descriptor.properties.title == "One: 1" }.first).handle
        #expect(returnedBtn0 == btn0)
    }
}
