import Foundation
import Testing

@testable import TepAndroid
@testable import TepCore

@Suite("The system's text size")
@MainActor
struct TextSizeTests {
    private struct Page: View {
        @Environment(\.dynamicTypeSize) private var size
        @ScaledMetric(relativeTo: .title) private var gap: CGFloat = 10
        @State private var number = Int.random(in: 1..<1_000_000)
        var body: some View { Text(verbatim: "\(size) \(gap) \(number)") }
    }

    @Test func aViewHasItAndKeepsItsStateWhenItChanges() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Page())
        func words() throws -> [Substring] {
            try #require(backend.findWidgets(where: { $0.descriptor.kind == .text }).first?.descriptor.properties.text).split(separator: " ")
        }
        let first = try words()
        #expect(first[0] == "large" && first[1] == "10.0")
        reconciler.setDynamicTypeSize(DynamicTypeSize(textScale: 2))
        let second = try words()
        #expect(second[0] == "accessibility4" && second[1] == "20.0" && second[2] == first[2])
    }

    @Test func viewThatFitsMeasuresTextAsLargeAsItIsShown() {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ViewThatFits(in: .horizontal) {
            HStack { Text("Twenty letters or so"); Text("wide") }
            Text("narrow")
        }.frame(width: 300))
        func shows(_ text: String) -> Bool { !backend.findWidgets(where: { $0.descriptor.properties.text == text }).isEmpty }
        #expect(shows("wide"))
        reconciler.setDynamicTypeSize(DynamicTypeSize(textScale: 2))
        #expect(shows("narrow") && !shows("wide"))
        reconciler.setDynamicTypeSize(.large)
        #expect(shows("wide"))
    }

    @Test func eachScaleHasTheNearestSize() {
        #expect([0.5, 0.85, 1, 1.15, 1.3, 1.5, 1.8, 2, 3].map { DynamicTypeSize(textScale: $0) }
            == [.xSmall, .small, .large, .xLarge, .xxxLarge, .accessibility1, .accessibility3, .accessibility4, .accessibility5])
        #expect(DynamicTypeSize.allCases.allSatisfy { DynamicTypeSize(textScale: $0.textScale) == $0 })
    }

    @Test func theAndroidHostTellsItInPercent() throws {
        let id = TepAndroidSessionRegistry.shared.createSession { Page() }
        defer { TepAndroidSessionRegistry.shared.destroySession(id: id) }
        let changed = try #require(TepAndroidSessionRegistry.shared.setAccessibilityJSON(sessionID: id, 2 + 200 * 256))
        #expect(changed.contains("accessibility4 20.0"))
        let back = try #require(TepAndroidSessionRegistry.shared.setAccessibilityJSON(sessionID: id, 2))
        #expect(back.contains("large 10.0"))
    }
}
