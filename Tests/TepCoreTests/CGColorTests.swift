import Foundation
import Testing
@testable import TepCore

@Suite("Colors of Core Graphics")
@MainActor
struct CGColorTests {
    @Test("A color picker changes a color of Core Graphics")
    func colorPicker() throws {
        var color = CGColor(srgbRed: 1, green: 0.5, blue: 0, alpha: 1)
        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ColorPicker("Color", selection: Binding(get: { color }, set: { color = $0 }), supportsOpacity: false))
        let picker = try #require(backend.findFirst(kind: .colorPicker))
        let shown = try #require(picker.descriptor.properties.color)
        #expect(abs(shown.red - 1) < 0.01 && abs(shown.green - 0.5) < 0.01 && shown.blue < 0.01)
        backend.enterText(picker.handle, text: "#0000FF")
        #expect(color.components?.map { ($0 * 100).rounded() } == [0, 0, 100, 100])
    }

    @Test("A gray of Core Graphics is a color as well")
    func gray() {
        let color = Color(cgColor: CGColor(gray: 0.5, alpha: 1)).value
        #expect(abs(color.red - color.blue) < 0.01 && color.opacity == 1 && color.red > 0.3 && color.red < 0.7)
    }

    @Test("Only a color that is the same everywhere is one of Core Graphics")
    func ofColor() {
        let components = Color(red: 1, green: 0.5, blue: 0).opacity(0.5).cgColor?.components
        #expect(components?.map { ($0 * 100).rounded() } == [100, 50, 0, 50])
        #expect(Color.white.cgColor != nil && Color.accentColor.cgColor == nil && Color.primary.cgColor == nil && Color.red.cgColor == nil)
    }
}
