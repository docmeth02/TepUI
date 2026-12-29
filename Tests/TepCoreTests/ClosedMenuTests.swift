import Foundation
import Testing
@testable import TepAndroid
@testable import TepCore

@Suite("What a closed context menu costs")
@MainActor
struct ClosedMenuTests {
    private final class Log { var bodies = 0 }

    private struct Counted: View {
        let log: Log
        var body: some View {
            let _ = log.bodies += 1
            Button("Counted") {}
        }
    }

    private struct Rows: View {
        let log: Log
        var state = "closed"
        var body: some View {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(0..<106, id: \.self) { row in
                        Button("Item \(row)") {}
                            .buttonStyle(.plain)
                            .contextMenu {
                                ForEach(0..<8, id: \.self) { Button("\(state) \($0)") {} }
                                Divider()
                                Counted(log: log)
                            }
                    }
                }
            }
        }
    }

    private struct Page: View {
        let log: Log
        @State private var state = "first"
        var body: some View {
            Button("Change") { state = "second" }
            Rows(log: log, state: state)
        }
    }

    @Test("The same for a pull-down menu, which shows its label")
    func closedPullDown() throws {
        let backend = ComposeBackend(), reconciler = Reconciler(backend: backend), log = Log()
        defer { reconciler.unmount() }
        reconciler.mount(Menu { Button("First") {}; Counted(log: log) } label: { Text(verbatim: "label") })
        let menu = try #require(backend.liveWidgets.first { $0.value.kind == .menu })
        #expect(menu.value.properties.fillsWhenOpened == true && log.bodies == 0)
        #expect(backend.liveWidgets.values.compactMap { $0.properties.text ?? $0.properties.title }.filter { !$0.isEmpty } == ["label"])
        try backend.applyInboundEventJSON(Data(#"{"type": "boolChanged", "handle": \#(menu.key.rawValue), "boolValue": true}"#.utf8))
        reconciler.flushIfNeeded()
        #expect(log.bodies == 1 && backend.liveWidgets.values.contains { $0.properties.title == "First" })
    }

    @Test("Nothing in it is evaluated before it opens, and then it shows what is so now")
    func closedMenus() throws {
        let backend = ComposeBackend(), reconciler = Reconciler(backend: backend), log = Log()
        defer { reconciler.unmount() }
        reconciler.mount(VStack { Page(log: log) })
        func titles() -> [String] { backend.liveWidgets.values.compactMap { $0.properties.title } }
        func send(_ event: String, to handle: WidgetHandle, _ more: String = "") throws {
            try backend.applyInboundEventJSON(Data(#"{"type": "\#(event)", "handle": \#(handle.rawValue)\#(more)}"#.utf8))
            reconciler.flushIfNeeded()
        }
        #expect(titles().filter { $0.hasPrefix("Item") }.count == 20 && titles().count == 21 && log.bodies == 0)
        try send("click", to: try #require(backend.liveWidgets.first { $0.value.properties.title == "Change" }?.key))
        #expect(titles().count == 21 && log.bodies == 0)
        try send("boolChanged", to: try #require(backend.liveWidgets.first { $0.value.kind == .contextMenu }?.key), #", "boolValue": true"#)
        #expect(titles().filter { $0.hasPrefix("second") }.count == 8 && !titles().contains { $0.hasPrefix("first") } && log.bodies == 1)
    }
}
