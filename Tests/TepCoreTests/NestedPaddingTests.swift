import Foundation
@testable import TepCore
import Testing

@Suite("Nested padding")
@MainActor
struct NestedPaddingTests {
    @Test("Consecutive paddings add up, as nested paddings do in SwiftUI")
    func consecutivePaddingsAdd() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(
            VStack {
                Text("chip").padding(.horizontal, 12).padding(.vertical, 8).background(Color.red)
                Text("twice").padding(4).padding(.leading, 6)
            }
        )
        let texts = backend.widgets.values.filter { $0.descriptor.kind == .text }.map(\.descriptor.properties)
        let chip = try #require(texts.first { $0.text == "chip" })
        #expect(chip.padding == EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        #expect(chip.paddingInsideBackground == true)
        let twice = try #require(texts.first { $0.text == "twice" })
        #expect(twice.padding == EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 4))
    }

    @Test("A border is around the padding that came before it, and inside the one that comes after")
    func paddingInsideBorder() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(
            VStack {
                Text("inside").padding(10).border(Color.red, width: 4)
                Text("outside").border(Color.red, width: 4).padding(10)
                Text("filled").background(Color.blue).padding(10).border(Color.red, width: 4)
            }
        )
        let texts = backend.widgets.values.filter { $0.descriptor.kind == .text }.map(\.descriptor.properties)
        let inside = try #require(texts.first { $0.text == "inside" })
        #expect(inside.paddingInsideBackground == true && inside.borderWidth == 4 && inside.padding?.top == 10)
        let outside = try #require(texts.first { $0.text == "outside" })
        #expect(outside.paddingInsideBackground != true && outside.borderWidth == 4 && outside.padding?.top == 10)
        // The blue is only behind the text: the padding and the border are of a view around it.
        let filled = try #require(texts.first { $0.text == "filled" })
        #expect(filled.backgroundColor != nil && filled.padding == nil && filled.borderWidth == nil)
        let around = backend.widgets.values.map(\.descriptor).first { $0.kind != .text && $0.properties.borderWidth == 4 }
        #expect(around?.properties.padding?.top == 10 && around?.properties.paddingInsideBackground == true)
    }
}
