import Foundation
@testable import TepCore
import Testing

/// What starts in a `GeometryReader` starts with the size that its host lays it out at.
@Suite("What appears in a reader knows its size") @MainActor
final class ReaderSizeTests {
    private final class Log { var lines: [String] = [] }

    private struct Page: View {
        let log: Log
        var isPlain = false
        var body: some View {
            GeometryReader { geometry in
                if isPlain {
                    Text("plain").onAppear { log.lines.append("plain") }
                } else {
                    let width = Int(geometry.size.width)
                    Text("a text")
                        .onAppear { log.lines.append("appear \(width)") }
                        .onChange(of: width) { log.lines.append("change \($0) \($1)") }
                        .task { log.lines.append("task \(width)") }
                }
            }
        }
    }

    private var live: [Reconciler] = []

    private func mount(_ page: some View, reports: Bool = true) -> MockBackend {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = reports
        let reconciler = Reconciler(backend: backend)
        live.append(reconciler)
        reconciler.mount(page)
        return backend
    }

    private func layOut(_ backend: MockBackend, width: CGFloat) throws {
        let reader = try #require(backend.widgets.values.first { $0.descriptor.properties.gestureKind == "geometry" })
        backend.layOut(reader.handle, size: CGSize(width: width, height: 40))
        live.last?.flushIfNeeded()
    }

    @Test("They wait for the first size, which is no change")
    func firstSize() async throws {
        let log = Log()
        let backend = mount(Page(log: log))
        #expect(log.lines == [])
        try layOut(backend, width: 320)
        #expect(log.lines == ["appear 320"])
        for _ in 0..<50 where log.lines.count < 2 { await Task.yield() }
        #expect(log.lines == ["appear 320", "task 320"])
        try layOut(backend, width: 300)
        #expect(log.lines == ["appear 320", "task 320", "change 320 300"])
    }

    @Test("So does one that doesn't read it, once")
    func notReading() throws {
        let log = Log()
        let backend = mount(Page(log: log, isPlain: true))
        #expect(log.lines == [])
        try layOut(backend, width: 320)
        try layOut(backend, width: 300)
        #expect(log.lines == ["plain"])
    }

    @Test("Without a size after a while, or from a host that never tells, they start as they are")
    func noSize() async throws {
        let never = Log()
        _ = mount(Page(log: never, isPlain: true), reports: false)
        #expect(never.lines == ["plain"])
        let hidden = Log()
        _ = mount(Page(log: hidden, isPlain: true))
        #expect(hidden.lines == [])
        for _ in 0..<200 where hidden.lines.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(hidden.lines == ["plain"])
    }

    @Test("A frame of a fixed size is known at once")
    func fixedFrame() {
        let log = Log()
        _ = mount(Page(log: log, isPlain: true).frame(width: 100, height: 50))
        #expect(log.lines == ["plain"])
    }
}
