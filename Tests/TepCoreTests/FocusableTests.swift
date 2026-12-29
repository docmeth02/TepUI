import Testing
@testable import TepCore

@Suite("focusable") @MainActor
struct FocusableTests {
    @Test("The screen reader's focus follows its state, and the state follows it")
    func screenReaderFocus() throws {
        enum Field { case name, mail }
        struct Root: View {
            @AccessibilityFocusState var field: Field?
            var body: some View {
                Button("Check") { field = .mail }
                Text(verbatim: "at \(field.map { "\($0)" } ?? "none")")
                Text(verbatim: "Name").accessibilityFocused($field, equals: .name)
                Text(verbatim: "Mail").accessibilityFocused($field, equals: .mail)
            }
        }
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Root())
        func wanted() -> [String] {
            backend.findWidgets { $0.descriptor.properties.accessibilityActions != nil }
                .sorted { $0.handle.rawValue < $1.handle.rawValue }.compactMap { $0.descriptor.properties.accessibilityActions?.first?.name }
        }
        func isShown(_ text: String) -> Bool { !backend.findWidgets { $0.descriptor.properties.text == text }.isEmpty }
        let name = try #require(backend.findWidgets { $0.descriptor.properties.text == "Name" }.first?.handle)
        #expect(wanted() == ["false", "false"])
        backend.tap(try #require(backend.findFirst(kind: .button)?.handle))
        reconciler.flushIfNeeded()
        #expect(wanted() == ["false", "true"] && isShown("at mail"))
        // The person moves it.
        backend.performAccessibilityAction(name, at: 0, increments: true)
        reconciler.flushIfNeeded()
        #expect(wanted() == ["true", "false"] && isShown("at name"))
        backend.performAccessibilityAction(name, at: 0, increments: false)
        reconciler.flushIfNeeded()
        #expect(wanted() == ["false", "false"] && isShown("at none"))
    }

    @Test("What a screen reader says of a view with keys is of the view that has the focus")
    func speechWithKeys() throws {
        struct Root: View {
            var body: some View {
                VStack { Text(verbatim: "Bars") }.focusable()
                    .onKeyPress(.rightArrow) { .handled }
                    .accessibilityLabel("Chart").accessibilityValue("Second bar").accessibilityHint("Arrows choose a bar")
                    .accessibilityAction(named: "Table") {}
                    .opacity(0.5)
            }
        }
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(Root())
        let chart = try #require(backend.findWidgets { $0.descriptor.properties.isFocusable == true }.first).descriptor.properties
        #expect(chart.accessibilityLabel == "Chart" && chart.accessibilityValue == "Second bar")
        #expect(chart.accessibilityHint == "Arrows choose a bar" && chart.accessibilityActions?.count == 1)
        let keys = try #require(backend.findWidgets { $0.descriptor.properties.gestureKind == "keyPress" }.first).descriptor.properties
        #expect(keys.accessibilityLabel == nil && keys.accessibilityValue == nil && keys.accessibilityActions == nil && keys.opacity == 0.5)
    }

    @Observable @MainActor
    fileprivate final class Model { var version = 0 }

    private struct Root: View {
        let model: Model
        var body: some View {
            VStack {
                Text(verbatim: "yes \(model.version)").focusable()
                Text(verbatim: "no").focusable(false)
                Text(verbatim: "keys").focusable(interactions: .activate)
            }
        }
    }

    @Test("A focusable view keeps the focus the user gave it through updates")
    func keepsFocus() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        let model = Model()
        reconciler.mount(Root(model: model))
        func text(_ text: String) -> MockBackend.WidgetRecord? {
            backend.findWidgets { $0.descriptor.properties.text == text }.first
        }
        let view = try #require(text("yes 0"))
        #expect(view.descriptor.properties.isFocused == false && text("no")?.descriptor.properties.isFocused == nil)
        #expect(view.descriptor.properties.isFocusable == true && text("no")?.descriptor.properties.isFocusable == nil)
        // A click gives it the focus, as on a Mac, but not to one that is only activated.
        #expect(view.descriptor.properties.takesFocusOnClick == true && text("no")?.descriptor.properties.takesFocusOnClick == nil)
        #expect(text("keys")?.descriptor.properties.isFocusable == true && text("keys")?.descriptor.properties.takesFocusOnClick == nil)
        backend.setFocused(view.handle, isFocused: true)
        model.version = 1
        reconciler.flushIfNeeded()
        #expect(text("yes 1")?.descriptor.properties.isFocused == true)
        backend.setFocused(view.handle, isFocused: false)
        model.version = 2
        reconciler.flushIfNeeded()
        #expect(text("yes 2")?.descriptor.properties.isFocused == false)
    }
}
