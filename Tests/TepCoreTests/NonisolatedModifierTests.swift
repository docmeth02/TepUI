import Testing
@testable import TepCore

/// As in SwiftUI, an extension that isn't of the main actor can use the modifiers. This file only has to compile.
nonisolated extension TepCore.View {
    func grouped(_ label: String) -> some TepCore.View {
        accessibilityElement(children: .contain).accessibilityLabel(label)
    }

    func dressed() -> some TepCore.View {
        padding(4).frame(width: 90).font(.title).foregroundStyle(TepCore.Color.red).background(TepCore.Color.blue)
            .lineLimit(2, reservesSpace: true).opacity(0.5).disabled(true).tint(.red).id("dressed").environment(\.isEnabled, true).background(TepCore.Text("behind"))
    }
}

@Suite("Modifiers off the main actor")
@MainActor
struct NonisolatedModifierTests {
    @Test("Views from such an extension show as others do")
    func shows() {
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(TepCore.Text("text").grouped("name").dressed())
        #expect(!backend.findWidgets { $0.descriptor.properties.text == "text" }.isEmpty)
    }
}
