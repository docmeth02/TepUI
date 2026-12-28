#if os(Linux) && canImport(CGTK4Adwaita)
import CGTK4Adwaita
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

extension GTK4LiveBackendTests {
    @MainActor
    private func show(_ view: some View, _ body: @MainActor (GTK4AdwaitaBackend, Reconciler) async throws -> Void) async throws {
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        defer { reconciler.unmount() }
        var thrown: (any Error)?
        await backend.withLiveTestWindow(width: 400, height: 400) {
            for _ in 0..<12 {
                GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                reconciler.flushIfNeeded()
                try? await Task.sleep(for: .milliseconds(17))
            }
            do { try await body(backend, reconciler) } catch { thrown = error }
        }
        if let thrown { throw thrown }
    }

    @Test("Return in a text field presses the default button, unless that is disabled or behind the field's dialog")
    func liveDefaultButton() async throws {
        struct Form: View {
            @State var name = ""
            @State var count = 0
            @State var submitted = 0
            @State var showsSheet = false
            var body: some View {
                VStack {
                    TextField("Name", text: $name).named("name")
                    TextField("Other", text: $name).onSubmit { submitted += 1 }.named("other")
                    TextField("Last", text: $name).onSubmit { name = "" }.named("last")
                    Button("Go") { count += 1 }.keyboardShortcut(.defaultAction).disabled(name.isEmpty)
                    Button("Sheet") { showsSheet = true }
                    Text("count \(count) submitted \(submitted)")
                }
                .sheet(isPresented: $showsSheet) { TextField("Inside", text: $name).named("inside").padding(40) }
            }
        }
        try await show(Form()) { backend, reconciler in
            @MainActor func settle() async {
                for _ in 0..<12 {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(17))
                }
            }
            @MainActor func press(in placeholder: String) async throws {
                backend.emitSubmit(for: try #require(backend.liveWidgets.first { $0.value.kind == .textField && $0.value.properties.placeholder == placeholder }?.key))
                await settle()
            }
            @MainActor func shows(_ text: String) -> Bool { backend.liveWidgets.values.contains { $0.properties.text == text } }

            try await press(in: "Name")
            #expect(shows("count 0 submitted 0"))
            backend.emitNativeTextEdit(for: try #require(backend.liveWidgets.first { $0.value.properties.placeholder == "Name" }?.key), text: "a")
            await settle()
            try await press(in: "Name")
            #expect(shows("count 1 submitted 0"))
            try await press(in: "Other")
            #expect(shows("count 2 submitted 1"))
            backend.emitNativeClick(for: try #require(backend.liveWidgets.first { $0.value.properties.title == "Sheet" }?.key))
            await settle()
            try await press(in: "Inside")
            #expect(shows("count 2 submitted 1"))
            // The field's own action disables the button.
            try await press(in: "Last")
            #expect(shows("count 2 submitted 1"))
        }
    }

    @Test("Pages of a navigation have the room of the window, also with a toolbar, a search field or a grid")
    func livePagesFill() async throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let pages: [(name: String, page: AnyView, isTall: Bool)] = [
            ("toolbar", AnyView(ScrollView { Text("a").named("in") }.navigationTitle("T").toolbar { Button("A") {} }), false),
            ("search", AnyView(List { Text("a").named("in") }.searchable(text: .constant("")).navigationTitle("T")), false),
            ("canvas", AnyView(Canvas { context, size in context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(red)) }.named("in")), true),
            ("smallest", AnyView(List { Text("a") }.frame(minWidth: 100, minHeight: 100).accessibilityIdentifier("in")), true),
            ("grid", AnyView(LazyVGrid(columns: [GridItem(), GridItem()], spacing: 0) { red.frame(height: 40).named("in"); red.frame(height: 40) }), false),
        ]
        for (name, page, isTall) in pages {
            try await show(NavigationStack { page }) { backend, _ in
                let handle = try #require(backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == "in" }?.key)
                let size = backend.liveSize(of: handle)
                #expect(size.width > (["grid", "smallest"].contains(name) ? 150 : 5) && size.height > (isTall ? 300 : 10), "\(name): \(size)")
            }
        }
        // The focus is in the list then, but nothing is chosen.
        struct Plants: View {
            @State var plant: Int?
            var body: some View { List(selection: $plant) { Text("a").tag(1); Text("plant \(plant ?? 0)").tag(2) } }
        }
        try await show(Plants()) { backend, _ in
            #expect(backend.liveWidgets.values.contains { $0.properties.text == "plant 0" })
            let list = try #require(backend.liveWidgets.first { $0.value.kind == .list }?.key)
            #expect(backend.liveSelectedRow(of: list) == nil)
            backend.emitNativeListSelect(for: list, index: 0)
            #expect(backend.liveSelectedRow(of: list) == 0)
        }
    }

    @Test("A line beside a page is upright with something over it, and a view that comes first keeps to its greatest width")
    func liveLineAndWidths() async throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let page = HStack(spacing: 0) {
            red.frame(minWidth: 50, maxWidth: .infinity, maxHeight: .infinity).accessibilityIdentifier("page")
            Divider().overlay { Color.clear.frame(width: 9) }.zIndex(1).accessibilityIdentifier("line")
            List { Text("a") }.frame(minWidth: 40, maxWidth: 80, maxHeight: .infinity).layoutPriority(1).accessibilityIdentifier("side")
        }
        try await show(page) { backend, _ in
            @MainActor func size(_ name: String) throws -> (width: Double, height: Double) {
                let handle = try #require(backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == name }?.key)
                let size = backend.liveSize(of: handle)
                return (Double(size.width), Double(size.height))
            }
            let (whole, line, side) = (try size("page"), try size("line"), try size("side"))
            #expect(line.width < 12 && line.height > 200, "\(line)")
            #expect(side.width == 80 && whole.width > 150, "\(side) \(whole)")
        }
    }

    @Test("A custom layout shows each of the views that an app's own view is made of")
    func liveSeveralViewsInALayout() async throws {
        struct Row: Layout {
            func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
                CGSize(width: CGFloat(subviews.count) * 60, height: 40)
            }
            func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
                for (index, subview) in subviews.enumerated() {
                    subview.place(at: CGPoint(x: bounds.minX + CGFloat(index) * 60, y: bounds.minY), proposal: ProposedViewSize(width: 40, height: 40))
                }
            }
        }
        struct Beds: View {
            var body: some View {
                Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 40).named("first")
                Color(red: 0, green: 1, blue: 0).frame(width: 40, height: 40).named("second")
            }
        }
        try await show(Row { Beds() }) { backend, _ in
            for (name, color) in [("first", 0xFF0000), ("second", 0x00FF00)] {
                let handle = try #require(backend.liveWidgets.first { $0.value.properties.accessibilityIdentifier == name }?.key)
                #expect(backend.liveColor(of: handle, x: 20, y: 20) == color, "\(name)")
            }
        }
    }
}

private extension View {
    func named(_ name: String) -> some View { VStack(spacing: 0) { self }.accessibilityIdentifier(name) }
}
#endif
