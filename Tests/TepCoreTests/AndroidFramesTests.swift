import Foundation
import Testing
@testable import TepAndroid
@testable import TepCore

@MainActor
@Suite("Frames of the Android display")
struct AndroidFramesTests {
    struct Mover: View {
        @State var isAway = false
        var body: some View {
            Button("go") { withAnimation(.linear(duration: 1)) { isAway = true } }
            Text("a").offset(x: isAway ? 100 : 0)
        }
    }

    @Test("A batch asks for frames while something moves, and each frame moves it on")
    func frames() throws {
        let backend = ComposeBackend()
        let reconciler = Reconciler(backend: backend)
        defer { reconciler.unmount() }
        var time = 0.0
        reconciler.animator.clock = { time }
        reconciler.animator.patience = .seconds(600)
        reconciler.mount(VStack { Mover() })
        func batch() throws -> WireMutationBatch {
            reconciler.flushIfNeeded()
            return try JSONDecoder().decode(WireMutationBatch.self, from: backend.drainEncodedBatchJSON())
        }
        func x() -> Double { backend.liveWidgets.values.first { $0.properties.text == "a" }?.properties.offsetX ?? -1 }
        let frame = Data(#"{"type": "frame", "handle": 0}"#.utf8)
        #expect(try batch().wantsFrames == nil)
        let button = try #require(backend.liveWidgets.first { $0.value.kind == .button }?.key)
        try backend.applyInboundEventJSON(Data(#"{"type": "click", "handle": \#(button.rawValue)}"#.utf8))
        #expect(try batch().wantsFrames == true)
        time = 0.5
        try backend.applyInboundEventJSON(frame)
        let half = try batch()
        #expect(abs(x() - 50) < 0.01 && !half.mutations.isEmpty && half.wantsFrames == true)
        time = 1
        try backend.applyInboundEventJSON(frame)
        try backend.applyInboundEventJSON(frame)
        #expect(x() == 100)
        #expect(try batch().wantsFrames == nil)
    }

    @Test("A long list sends its first rows, and those that the host asks for")
    func longList() throws {
        let backend = ComposeBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(List { ForEach(0..<1000) { Text(verbatim: "\($0)") } })
        defer { reconciler.unmount() }
        func rows() -> [Int] { backend.liveWidgets.values.compactMap { $0.properties.text.flatMap { Int($0) } }.sorted() }
        #expect(rows() == Array(0..<40))
        let rest = try #require(backend.liveWidgets.first { $0.value.properties.lazyRows != nil })
        let group = try #require(rest.value.properties.lazyRows).group
        let sent = try #require(String(data: backend.drainEncodedBatchJSON(), encoding: .utf8))
        #expect(sent.contains("\"lazyRows\":[\(group),40,960,0,40,40,1000]"))
        try backend.applyInboundEventJSON(Data(#"{"type": "rowsNeeded", "handle": \#(rest.key.rawValue), "intValue": 500, "x": 530}"#.utf8))
        reconciler.flushIfNeeded()
        #expect(rows() == Array(500..<530))
    }
}
