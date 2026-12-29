#if !canImport(AppKit)
import Testing
@testable import TepCore

@Suite("NSCursor")
@MainActor
struct KitCursorTests {
    private struct Hovered: View {
        var body: some View {
            VStack {
                Text(verbatim: "a").onHover { $0 ? NSCursor.pointingHand.push() : NSCursor.pop() }
                Text(verbatim: "b").onHover { $0 ? NSCursor.iBeam.push() : NSCursor.pop() }
                Text(verbatim: "c").onContinuousHover {
                    if case .active = $0 { NSCursor.closedHand.set() } else { NSCursor.arrow.set() }
                }
            }
        }
    }

    @Test("A cursor that is pushed or set in a handler of the pointer is that of the view, until it is popped")
    func pushedAndSet() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Hovered())
        defer { reconciler.unmount() }
        // The widget around the text, which hears of the pointer.
        func around(_ text: String) -> MockBackend.WidgetRecord? {
            backend.widgets.values.first {
                $0.descriptor.properties.gestureKind == "hover" && $0.children.contains { backend.widgets[$0]?.descriptor.properties.text == text }
            }
        }
        func hover(_ text: String, _ isHovering: Bool) throws {
            backend.setHover(try #require(around(text)).handle, isHovering: isHovering)
            reconciler.flushIfNeeded()
        }
        func styles() -> [String?] {
            ["a", "b", "c"].map { around($0)?.descriptor.properties.pointerStyle }
        }
        #expect(styles() == [nil, nil, nil])
        try hover("a", true)
        #expect(styles() == ["link", nil, nil] && NSCursor.current === NSCursor.pointingHand)
        // The next view can hear of the pointer before the last one does.
        try hover("b", true)
        try hover("a", false)
        #expect(styles() == [nil, "horizontalText", nil])
        try hover("b", false)
        try hover("c", true)
        #expect(styles() == [nil, nil, "grabActive"] && NSCursor.current === NSCursor.arrow)
        try hover("c", false)
        #expect(styles() == [nil, nil, "default"])
        // Without a view it does nothing.
        NSCursor.crosshair.set()
        NSCursor.pop()
        #expect(styles() == [nil, nil, "default"])
    }
}
#endif
