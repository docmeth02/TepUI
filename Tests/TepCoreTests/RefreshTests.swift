import Foundation
import Testing
@testable import TepCore

@Suite("refreshable") @MainActor
struct RefreshTests {
    private final class Log { var refreshed = 0, evaluated = 0 }

    private struct Inside: View {
        @Environment(\.refresh) private var refresh
        let log: Log
        var body: some View {
            let _ = log.evaluated += 1
            Button(refresh == nil ? "None" : "Again") { Task { await refresh?() } }
        }
    }

    private struct Page: View {
        @State private var count = 0
        let log: Log
        var body: some View {
            Button("\(count)") { count += 1 }
            VStack { Inside(log: log) }.refreshable { log.refreshed += 1 }
        }
    }

    @Test("Views inside .refreshable can refresh, and aren't updated each time their page is")
    func insideRefreshes() async throws {
        let log = Log(), backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(Page(log: log))
        func button(_ title: String) throws -> WidgetHandle { try #require(backend.findWidgets { $0.descriptor.properties.title == title }.first?.handle) }
        backend.tap(try button("Again"))
        for _ in 0..<100 where log.refreshed == 0 { await Task.yield() }
        #expect(log.refreshed == 1)
        let before = log.evaluated
        backend.tap(try button("0"))
        reconciler.flushIfNeeded()
        _ = try button("1")
        #expect(log.evaluated == before)
    }

    @Test("Outside of .refreshable there is nothing to refresh")
    func outside() {
        let backend = MockBackend(), reconciler = Reconciler(backend: backend)
        reconciler.mount(Inside(log: Log()))
        #expect(backend.findWidgets { $0.descriptor.properties.title == "None" }.count == 1)
    }
}
