import Testing
@testable import TepCore

@MainActor
struct HoverEffectTests {
    private struct Both: CustomHoverEffect {
        func body(content: Content) -> some CustomHoverEffect { content.hoverEffect(.highlight).hoverEffect(.lift) }
    }

    @Test("Effects are made of the system's")
    func looks() {
        #expect(Both().resolvedLook == [.highlights, .lifts] && HoverEffect(Both()).look == [.highlights, .lifts])
        #expect(Both().hoverEffectDisabled().resolvedLook == [] && EmptyHoverEffect().resolvedLook == [])
        #expect(AutomaticHoverEffect().hoverEffect(.lift, isEnabled: false).resolvedLook == .automatic)
    }

    @Test("A view under the pointer is shaded or larger, and what the system draws keeps its own look")
    func views() async throws {
        /// h for shaded and l for larger, with the pointer on the view and then away from it.
        func seen(_ view: some View, after seconds: Double = 0) async throws -> String {
            let backend = MockBackend(autoFlush: true)
            let reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            func look() -> String {
                (backend.findWidgets { $0.descriptor.kind == .shape }.isEmpty ? "" : "h")
                    + (backend.findWidgets { ($0.descriptor.properties.scaleX ?? 1) > 1 }.isEmpty ? "" : "l")
            }
            let targets = backend.findWidgets { $0.descriptor.properties.gestureKind == "hover" }
            let target = try #require(targets.first)
            backend.setHover(target.handle, isHovering: true)
            reconciler.flushIfNeeded()
            // It grows for a moment.
            for _ in 0..<Int(seconds * 60) {
                try await Task.sleep(for: .milliseconds(17))
                backend.drainFlushes()
                reconciler.flushIfNeeded()
            }
            let over = look()
            backend.setHover(target.handle, isHovering: false)
            reconciler.flushIfNeeded()
            return over + "-" + look()
        }
        let text = Text(verbatim: "a"), button = Button("b") {}
        #expect(try await seen(text.hoverEffect()) == "h-")
        #expect(try await seen(text.hoverEffect(.lift), after: 0.4).hasPrefix("l"))
        #expect(try await seen(button.hoverEffect()) == "-")
        #expect(try await seen(button.hoverEffect(.highlight)) == "h-")
        #expect(try await seen(button.hoverEffect().defaultHoverEffect(.highlight)) == "h-")
        #expect(try await seen(text.hoverEffect().hoverEffectDisabled()) == "-")
        #expect(try await seen(text.hoverEffect(.lift, isEnabled: false)) == "-")
    }

    @Test("The preferred scheme is a preference, too")
    func preferredScheme() {
        final class Seen { var scheme: ColorScheme?? }
        let seen = Seen(), backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(
            Text(verbatim: "a").preferredColorScheme(.dark).onPreferenceChange(PreferredColorSchemeKey.self) { seen.scheme = $0 })
        #expect(seen.scheme == .some(.dark))
        struct Shows: View {
            @Environment(\.colorScheme) private var scheme
            var body: some View { Text(verbatim: "\(scheme)") }
        }
        let dark = MockBackend(autoFlush: true), reconciler = Reconciler(backend: dark)
        reconciler.mount(Shows().preference(key: PreferredColorSchemeKey.self, value: .dark))
        reconciler.flushIfNeeded()
        #expect(dark.findFirst(kind: .text)?.descriptor.properties.text == "dark")
    }
}
