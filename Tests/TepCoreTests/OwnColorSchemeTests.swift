import Foundation
import Testing
@testable import TepCore

@Suite("A color scheme for a part of the window")
@MainActor
struct OwnColorSchemeTests {
    private let backend = MockBackend(autoFlush: true)

    private func scheme(_ text: String) -> String? {
        backend.findWidgets { $0.descriptor.properties.text == text }.first?.descriptor.properties.preferredColorScheme
    }

    @Test("Only the outermost widget of a part carries it, and one with another scheme inside")
    func outermost() {
        Reconciler(backend: backend).mount(VStack {
            Text("a")
            VStack {
                Text("b")
                Text("c").colorScheme(.light)
            }
            .environment(\.colorScheme, .dark)
            Group { Text("d"); Text("e") }.colorScheme(.dark)
        })
        #expect(backend.findWidgets { $0.descriptor.kind == .vStack }.map(\.descriptor.properties.preferredColorScheme).filter { $0 != nil } == ["dark"])
        #expect(scheme("a") == nil && scheme("b") == nil && scheme("c") == "light")
        #expect(scheme("d") == "dark" && scheme("e") == "dark")
    }

    @Test("A sheet has the scheme of the view it is on, unless its content asks for another")
    func sheets() {
        Reconciler(backend: backend).mount(VStack {
            Text("a").sheet(isPresented: .constant(true)) { Text("in a") }.colorScheme(.dark)
            Text("b").sheet(isPresented: .constant(true)) { Text("in b").preferredColorScheme(.light) }.colorScheme(.dark)
        })
        let sheets = backend.findWidgets { $0.descriptor.kind == .sheet }.sorted { $0.handle.rawValue < $1.handle.rawValue }
        #expect(sheets.map(\.descriptor.properties.preferredColorScheme) == ["dark", "light"])
        #expect(scheme("a") == "dark" && scheme("in b") == nil)
    }

    @Test("What the whole window asks for is no part's own")
    func window() {
        Reconciler(backend: backend).mount(Text("a").preferredColorScheme(.dark))
        #expect(scheme("a") == nil)
    }
}
