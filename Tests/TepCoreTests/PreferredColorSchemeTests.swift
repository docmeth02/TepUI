@testable import TepCore
import Testing

@MainActor
@Suite("preferredColorScheme belongs to the window or sheet")
struct PreferredColorSchemeTests {
    private struct Scheme: View {
        let name: String
        @TepCore.Environment(\.colorScheme) private var scheme
        var body: some View { Text("\(name) \(scheme.rawValue)") }
    }

    private struct Page: View {
        @TepCore.State var windowScheme: ColorScheme?
        @TepCore.State var showsPlayer = true
        @TepCore.State var isUp = false
        @TepCore.State var isAsking = false

        var body: some View {
            VStack {
                Scheme(name: "beside")
                Button("Window dark") { windowScheme = .dark }
                Button("Leave") { showsPlayer = false }
                Button("Up") { isUp = true }
                if showsPlayer { Scheme(name: "player").preferredColorScheme(windowScheme) }
            }
            .fullScreenCover(isPresented: $isUp) {
                VStack {
                    Scheme(name: "cover beside")
                    Scheme(name: "cover").preferredColorScheme(isAsking ? .light : .dark)
                    Button("Light") { isAsking = true }
                    Button("Down") { isUp = false }
                }
            }
        }
    }

    private func start() -> (MockBackend, Reconciler, () -> [String]) {
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(Page())
        return (backend, reconciler, { backend.widgets.values.compactMap(\.descriptor.properties.text).sorted() })
    }

    private func tap(_ title: String, _ backend: MockBackend) throws {
        try backend.tap(#require(backend.findWidgets { $0.descriptor.properties.title == title }.first).handle)
    }

    @Test("A view gives its whole window a scheme, until it goes; then the system's holds again")
    func window() throws {
        let (backend, reconciler, texts) = start()
        #expect(texts() == ["beside light", "player light"])
        try tap("Window dark", backend)
        #expect(texts() == ["beside dark", "player dark"])
        reconciler.setColorScheme(.light)
        #expect(texts() == ["beside dark", "player dark"])
        try tap("Leave", backend)
        #expect(texts() == ["beside light"])
        reconciler.setColorScheme(.dark)
        #expect(texts() == ["beside dark"])
    }

    @Test("One in a cover is the cover's, which carries it for the host, and not the window's")
    func cover() throws {
        let (backend, reconciler, texts) = start()
        func ofSheet() -> String? { backend.findWidgets { $0.descriptor.kind == .sheet }.first?.descriptor.properties.preferredColorScheme }
        try tap("Up", backend)
        #expect(texts() == ["beside light", "cover beside dark", "cover dark", "player light"])
        #expect(ofSheet() == "dark" && reconciler.presentedSchemes.map(\.scheme) == [.dark])
        try tap("Light", backend)
        #expect(ofSheet() == "light")
        try tap("Down", backend)
        #expect(texts() == ["beside light", "player light"])
        #expect(reconciler.presentedSchemes.isEmpty)
    }

    @Test("A view that is dark from the start")
    func atStart() {
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(VStack { Scheme(name: "above"); Scheme(name: "it").preferredColorScheme(.dark) })
        #expect(backend.widgets.values.compactMap(\.descriptor.properties.text).sorted() == ["above dark", "it dark"])
    }
}
