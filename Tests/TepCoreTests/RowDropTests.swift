import Foundation
import Testing
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif
@testable import TepCore

@MainActor
private final class Shelf {
    var names = ["a", "b", "c"]
    var places: [String] = []
    var presses = 0
    var size = CGSize.zero
    var shown = 0
}

private struct ShelfBook: Identifiable { let id: String }

@MainActor
@Suite("Drops between rows, on tables and on buttons", .serialized)
struct RowDropTests {
    private let backend = MockBackend(autoFlush: true)
    private let shelf = Shelf()

    private func mount(_ view: some View) -> Reconciler {
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        return reconciler
    }

    private func targets() -> [WidgetHandle] { backend.findWidgets { $0.descriptor.properties.acceptsDrop == true }.map(\.handle) }

    private func drop(_ text: String, on row: Int, y: Double) throws -> Bool {
        let all = targets()
        try #require(all.count > row)
        backend.layOut(all[row], size: CGSize(width: 100, height: 40))
        return backend.deliverDrop(all[row], items: [text], at: CGPoint(x: 5, y: y))
    }

    #if !os(Windows)
    @Test("A tab takes what is dropped on its button, and a section that for its tabs", arguments: [AdaptableTabBarPlacement.tabBar, .sidebar])
    func tabs(placement: AdaptableTabBarPlacement) throws {
        let shelf = shelf
        let reconciler = mount(TabView {
            Tab("One", systemImage: "star") { Text("one") }
            Tab("Two", systemImage: "star") { Text("two") }.dropDestination(for: String.self) { shelf.places.append("two \($0.joined())") }
            TabSection("More") {
                Tab("Three", systemImage: "star") { Text("three") }
            }
            .dropDestination(for: String.self) { shelf.places.append("more \($0.joined())") }
        }
        .defaultAdaptableTabBarPlacement(placement))
        defer { reconciler.unmount() }
        let tabs = try #require(backend.findFirst(kind: .tabView))
        #expect(tabs.descriptor.properties.tabParts?.filter { $0.hasPrefix("drop") } == ["drop:1", "drop:2"])
        #expect(targets().count == 2 && targets().allSatisfy(tabs.children.contains))
        #expect(try drop("x", on: 0, y: 5) && drop("y", on: 1, y: 5))
        #expect(Set(shelf.places) == ["two x", "more y"])
    }
    #endif

    @Test("What is dropped on the upper half of a row goes before it, and on the lower half after it")
    func between() throws {
        let shelf = shelf
        let reconciler = mount(List {
            ForEach(shelf.names, id: \.self) { Text($0) }
                .dropDestination(for: String.self) { items, index in shelf.places.append("\(items.joined()) \(index)") }
        })
        defer { reconciler.unmount() }
        #expect(targets().count == 3)
        #expect(try drop("x", on: 0, y: 5))
        #expect(try drop("x", on: 0, y: 35))
        #expect(try drop("y", on: 2, y: 35))
        #expect(shelf.places == ["x 0", "x 1", "y 3"])
    }

    @Test("Rows that move also take what comes from elsewhere")
    func movingRows() throws {
        let shelf = shelf
        let reconciler = mount(List {
            ForEach(shelf.names, id: \.self) { Text($0) }
                .onMove { from, to in shelf.places.append("moved \(Array(from)) \(to)") }
                .onInsert(of: [.text]) { index, providers in shelf.places.append("inserted \(providers.count) \(index)") }
        })
        defer { reconciler.unmount() }
        let payload = try #require(backend.findWidgets { $0.descriptor.properties.dragPayload != nil }.first?.descriptor.properties.dragPayload)
        #expect(try drop(payload, on: 2, y: 5))
        #expect(try drop("hello", on: 1, y: 5))
        #expect(shelf.places == ["moved [0] 3", "inserted 1 1"])
    }

    @Test("Rows of a table can be dragged, and things dropped on them and between them")
    func table() throws {
        let shelf = shelf
        let reconciler = mount(Table(of: ShelfBook.self) {
            TableColumn("Name") { Text($0.id) }
        } rows: {
            ForEach(shelf.names.map(ShelfBook.init)) { book in
                TableRow(book).draggable("book \(book.id)")
            }
            .dropDestination(for: String.self) { index, items in shelf.places.append("\(items.joined()) \(index)") }
            TableRow(ShelfBook(id: "last"))
                .dropDestination(for: String.self) { items in shelf.places.append("\(items.joined()) on last") }
        })
        defer { reconciler.unmount() }
        let rows = backend.findWidgets { $0.descriptor.kind == .tableRow }
        try #require(rows.count == 4)
        let payload = try #require(rows[1].descriptor.properties.dragPayload)
        #expect(_DragCenter.began(payload, at: .zero) == "book b")
        _DragCenter.ended(accepted: false)
        #expect(rows[3].descriptor.properties.dragPayload == nil)
        #expect(try drop("x", on: 1, y: 35))
        #expect(try drop("y", on: 3, y: 5))
        #expect(shelf.places == ["x 2", "y on last"])
    }

    @Test("The cells of a table's row have its menu")
    func tableMenu() {
        let reconciler = mount(Table(of: ShelfBook.self) {
            TableColumn("Name") { Text($0.id) }
            TableColumn("Again") { Text($0.id) }
        } rows: {
            TableRow(ShelfBook(id: "a")).contextMenu { Button("Lend") {} }
            TableRow(ShelfBook(id: "b"))
        })
        defer { reconciler.unmount() }
        #expect(backend.findWidgets { $0.descriptor.kind == .contextMenu }.count == 2)
    }

    @Test("A preview is drawn when the drag begins, with the environment of the view")
    func preview() throws {
        let shelf = shelf, old = _ViewPictures.draw
        defer { _ViewPictures.draw = old }
        var found: [String] = []
        _ViewPictures.draw = { view, _, scale in
            let other = MockBackend(autoFlush: true), reconciler = Reconciler(backend: other)
            reconciler.mount(view)
            defer { reconciler.unmount() }
            found = other.findWidgets { $0.descriptor.kind == .text }.compactMap(\.descriptor.properties.text)
            return _ViewPicture(rgba: Data(count: 4), width: 1, height: 1)
        }
        struct Look: View {
            @Environment(\.locale) var locale
            var body: some View { Text("in \(locale.identifier)") }
        }
        let reconciler = mount(VStack {
            Text("one").draggable("1") { Look() }
            Text("two").draggable("2")
        }.environment(\.locale, Locale(identifier: "nl_NL")))
        defer { reconciler.unmount() }
        let payloads = backend.findWidgets { $0.descriptor.properties.dragPayload != nil }.compactMap(\.descriptor.properties.dragPayload)
        try #require(payloads.count == 2)
        #expect(_DragCenter.began(payloads[0], at: .zero) == "1")
        #expect(_DragCenter.picture(scale: 2)?.width == 1)
        #expect(found == ["in nl_NL"])
        _DragCenter.ended(accepted: false)
        #expect(_DragCenter.began(payloads[1], at: .zero) == "2")
        #expect(_DragCenter.picture(scale: 2) == nil)
        _DragCenter.ended(accepted: false)
        _ = shelf
    }

    @Test("While there are no rows, the list, section or table takes the drops")
    func emptyRows() throws {
        let shelf = shelf
        shelf.names = []
        func rows() -> some View {
            ForEach(shelf.names, id: \.self) { Text($0) }
                .onInsert(of: [.plainText]) { index, items in shelf.places.append("\(items.count) at \(index)") }
        }
        for view in [AnyView(List { rows() }), AnyView(List { Section("One") { Text("x") }; Section("Two") { rows() } })] {
            let reconciler = mount(view)
            backend.drainFlushes()
            #expect(targets().count == 1)
            #expect(try drop("x", on: 0, y: 30))
            reconciler.unmount()
        }
        #expect(shelf.places == ["1 at 0", "1 at 0"])
        let reconciler = mount(Table(of: ShelfBook.self) {
            TableColumn("Name") { Text($0.id) }
        } rows: {
            ForEach(shelf.names.map(ShelfBook.init)) { TableRow($0) }
                .dropDestination(for: String.self) { index, items in shelf.places.append("\(items.joined()) \(index)") }
        })
        defer { reconciler.unmount() }
        backend.drainFlushes()
        #expect(backend.widgets[try #require(targets().first)]?.descriptor.kind == .table)
        #expect(try drop("y", on: 0, y: 30))
        #expect(shelf.places.last == "y 0")
    }

    @Test("Held over a link, a closed group or a tab, something opens it")
    func springLoadingElsewhere() async throws {
        let reconciler = mount(TabView {
            Tab("One", systemImage: "star") {
                NavigationStack {
                    DisclosureGroup("More") { Text("inside").dropDestination(for: String.self) { (_, _: CGPoint) in true } }
                    NavigationLink("Go") { Text("there") }
                }
            }
            Tab("Two", systemImage: "star") { Text("second") }
        }
        .springLoadingBehavior(.enabled))
        defer { reconciler.unmount() }
        backend.drainFlushes()
        func target(_ kind: WidgetKind) throws -> WidgetHandle {
            try #require(backend.findWidgets { $0.descriptor.kind == kind && $0.descriptor.properties.acceptsDrop == true }.first?.handle)
        }
        func hold(_ handle: WidgetHandle, until isDone: () -> Bool) async throws {
            backend.setHover(handle, isHovering: true)
            for _ in 0..<100 where !isDone() {
                try await Task.sleep(for: .milliseconds(50))
                backend.drainFlushes()
            }
            #expect(isDone())
        }
        func shows(_ text: String) -> Bool { !backend.findWidgets { $0.descriptor.properties.text == text }.isEmpty }
        let group = try target(.disclosureGroup)
        try await hold(group) { shows("inside") }
        #expect(backend.widgets[group]?.descriptor.properties.acceptsDrop != true && !_DragCenter.isRefused, "what is in it takes drops now")
        let link = try target(.navigationLink)
        try await hold(link) { shows("there") }
        backend.setHover(link, isHovering: false)
        #if !os(Windows)
        let tabs = try #require(backend.findFirst(kind: .tabView))
        #expect(tabs.descriptor.properties.tabParts == ["drop:0", "drop:1"])
        let second = try #require(tabs.children.last)
        try await hold(second) { shows("second") }
        backend.setHover(second, isHovering: false)
        #endif
    }

    @Test("A button is pressed by holding something over it, but not by passing over it")
    func springLoading() async throws {
        let shelf = shelf
        let reconciler = mount(VStack {
            Button("Open") { shelf.presses += 1 }.springLoadingBehavior(.enabled)
            Button("Other") {}
        })
        defer { reconciler.unmount() }
        let all = targets()
        try #require(all.count == 1)
        backend.setHover(all[0], isHovering: true)
        #expect(_DragCenter.isRefused)
        backend.setHover(all[0], isHovering: false)
        #expect(!_DragCenter.isRefused)
        try await Task.sleep(for: .seconds(_SpringLoading.delay + 0.3))
        #expect(shelf.presses == 0)
        backend.setHover(all[0], isHovering: true)
        for _ in 0..<100 where shelf.presses == 0 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(shelf.presses == 1)
        backend.setHover(all[0], isHovering: false)
        #expect(!backend.deliverDrop(all[0], items: ["x"]))
    }

    @Test("A drop session knows the size of the view")
    func size() throws {
        let shelf = shelf
        let reconciler = mount(Text("here").dropDestination(for: String.self) { _, session in shelf.size = session.size })
        defer { reconciler.unmount() }
        #expect(try drop("x", on: 0, y: 5))
        #expect(shelf.size == CGSize(width: 100, height: 40))
    }

    @Test("A window moves once the mouse has gone some way")
    func windowDrag() throws {
        let shelf = shelf, old = _WindowDragging.begin
        defer { _WindowDragging.begin = old }
        _WindowDragging.begin = { shelf.shown += 1 }
        let reconciler = mount(Text("title").gesture(WindowDragGesture()))
        defer { reconciler.unmount() }
        let handle = try #require(backend.findWidgets { $0.descriptor.properties.gestureKind != nil }.first).handle
        for x in [1.0, 6, 9] {
            backend.sendGestureEvent(handle, event: GestureEvent(kind: .drag, phase: .changed, startX: 0, startY: 0, x: x, y: 0))
        }
        #expect(shelf.shown == 1)
    }
}
