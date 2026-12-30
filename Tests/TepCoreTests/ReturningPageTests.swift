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
}
