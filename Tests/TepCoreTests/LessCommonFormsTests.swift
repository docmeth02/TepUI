import Foundation
import Testing
@testable import TepCore

/// Forms of rows, styles and values that few apps write.
@MainActor
@Suite("Less common forms")
struct LessCommonFormsTests {
    private struct Row: Identifiable, Equatable { let id: Int; var name: String }
    private let rows = [Row(id: 1, name: "One"), Row(id: 2, name: "Two")]
    private final class Box<Value> { var value: Value; init(_ value: Value) { self.value = value } }

    @Test("A table's row says when the pointer is over it, has a menu, and can refuse to be selected")
    func tableRows() throws {
        let hovered = Box<[String]>([]), chosen = Box<Int?>(nil), rows = rows
        let table = Table(of: Row.self, selection: Binding(get: { chosen.value }, set: { chosen.value = $0 })) {
            TableColumn("Name") { (row: Row) in TepCore.Text(row.name) }
            TableColumn("Number") { (row: Row) in TepCore.Text("\(row.id)") }
        } rows: {
            TepCore.ForEach(rows) { row in
                TableRow(row).onHover { hovered.value.append("\(row.id) \($0)") }.selectionDisabled(row.id == 2)
                    .contextMenu { TepCore.Button("Remove \(row.id)") {} } preview: { TepCore.Text("Preview") }
            }
        }
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(table)
        reconciler.flushIfNeeded()
        let shown = backend.findWidgets { $0.descriptor.kind == .tableRow }.sorted { $0.handle.rawValue < $1.handle.rawValue }
        #expect(shown.count == 2)
        for row in shown { backend.tap(row.handle) }
        #expect(chosen.value == 1)
        #expect(!backend.findWidgets { $0.descriptor.properties.title == "Remove 2" }.isEmpty)
        let cells = backend.findWidgets { $0.descriptor.kind == .group }.map(\.handle)
        // From one cell to the next is still the same row.
        backend.setHover(cells[0], isHovering: true)
        backend.setHover(cells[1], isHovering: true)
        backend.setHover(cells[0], isHovering: false)
        #expect(hovered.value.count == 1)
        backend.setHover(cells[1], isHovering: false)
        #expect(hovered.value.map { $0.hasSuffix("true") } == [true, false])
        reconciler.flushIfNeeded()
    }

    private struct MixedStyle: TepCore.ToggleStyle {
        func makeBody(configuration: Configuration) -> some TepCore.View {
            TepCore.Text(configuration.isMixed ? "some" : configuration.isOn ? "all" : "none")
        }
    }

    private struct Direction: TepCore.Layout {
        let seen: Box<TepCore.LayoutDirection?>
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            seen.value = subviews.layoutDirection
            return CGSize(width: 10, height: 10)
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
    }

    private func texts(_ view: some TepCore.View) -> [String] {
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        reconciler.flushIfNeeded()
        return backend.findWidgets { $0.descriptor.kind == .text }.compactMap { $0.descriptor.properties.text }
    }

    @Test("A toggle's style knows when only some of its values are on")
    func mixed() {
        func shown(_ values: [Bool]) -> [String] {
            texts(TepCore.Toggle(sources: values.map { TepCore.Binding.constant($0) }, isOn: \.self) { TepCore.Text("All") }.toggleStyle(MixedStyle()))
        }
        #expect(shown([true, false]) == ["some"])
        #expect(shown([true, true]) == ["all"])
        #expect(shown([false, false]) == ["none"])
    }

    @Test("A layout knows the direction, and views read what is set around them")
    func environment() {
        let seen = Box<TepCore.LayoutDirection?>(nil)
        _ = texts(Direction(seen: seen) { TepCore.Text("a") }.environment(\.layoutDirection, .rightToLeft))
        #expect(seen.value == .rightToLeft)
        var values = TepCore.EnvironmentValues()
        #expect(values.contentTransition == .identity && values.backgroundStyle == nil)
        values.contentTransition = .opacity
        values.backgroundStyle = TepCore.AnyShapeStyle(TepCore.Color.white)
        #expect(values.contentTransition == .opacity)
        #expect(values.backgroundStyle?._resolvedColorValue == TepCore.Color.white._resolvedColorValue)
    }

    @Test("The name that an app gives a view from outside goes before the view's own")
    func outerNames() {
        struct Icon: TepCore.View {
            var body: some TepCore.View { TepCore.Text("x").accessibilityLabel("Icon").accessibilityValue("small").accessibilityHint("Opens") }
        }
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(Icon().accessibilityLabel("Settings"))
        reconciler.flushIfNeeded()
        let properties = backend.findWidgets { $0.descriptor.kind == .text }.first?.descriptor.properties
        #expect(properties?.accessibilityLabel == "Settings")
        #expect(properties?.accessibilityValue == "small" && properties?.accessibilityHint == "Opens")
    }

    @Test("Guides of several views meet in the middle, and bindings have the identity of their value")
    func values() {
        #expect(TepCore.VerticalAlignment.center.combineExplicit([1, nil, 3]) == 2)
        #expect(TepCore.HorizontalAlignment.leading.combineExplicit([nil]) == nil)
        #expect(TepCore.Binding.constant(rows[1]).id == 2)
        #expect(ScrollGeometry(contentOffset: CGPoint(x: 0, y: 5), containerSize: CGSize(width: 10, height: 20)).bounds == CGRect(x: 0, y: 5, width: 10, height: 20))
        #expect(TepCore.RoundedRectangle(cornerRadius: 4).cornerSize == CGSize(width: 4, height: 4))
    }

    @Test("A column sorts by the comparator it was given")
    func sortedColumn() throws {
        let order = Box([KeyPathComparator(\Row.id)])
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(Table(of: Row.self, sortOrder: Binding(get: { order.value }, set: { order.value = $0 })) {
            TableColumn("Name", sortUsing: KeyPathComparator(\Row.name)) { TepCore.Text($0.name) }
        } rows: { TableRow(rows[0]) })
        reconciler.flushIfNeeded()
        let table = try #require(backend.findWidgets { $0.descriptor.kind == .table }.first)
        backend.setDoubleValue(table.handle, value: 0)
        #expect(order.value.map(\.keyPath) == [\Row.name, \Row.id])
        reconciler.flushIfNeeded()
    }

    @Test("Some of the views that a container got are shown as they are")
    func slice() {
        let shown = texts(TepCore.Group(subviews: TepCore.ForEach(["a", "b", "c"], id: \.self) { TepCore.Text($0) }) { all in all[1...] })
        #expect(shown == ["b", "c"])
    }

    @Test("What gestures give, orientations and priorities can be compared")
    func comparisons() {
        typealias Both = SimultaneousGesture<TepCore.LongPressGesture, TepCore.LongPressGesture>.Value
        #expect(Both(first: true) == Both(first: true) && Both(first: true) != Both(second: true))
        #expect(ToolbarItemVisibilityPriority.low < .high)
        #expect(LayoutSubviews([LayoutSubview(id: 1)]) == LayoutSubviews([LayoutSubview(id: 1)]))
    }

    @Test("The scale of texts goes to all of them inside, except where one has its own")
    func textScale() {
        func size(_ view: some TepCore.View) -> Double? {
            let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            reconciler.flushIfNeeded()
            return backend.findWidgets { $0.descriptor.kind == .text }.first?.descriptor.properties.font?.pointSize
        }
        let own = size(TepCore.Text("a").font(.title).textScale(.secondary))
        #expect(own != nil && own != size(TepCore.Text("a").font(.title)))
        #expect(size(TepCore.VStack { TepCore.Text("a").font(.title) }.textScale(.secondary)) == own)
        #expect(size(TepCore.VStack { TepCore.Text("a").font(.title).textScale(.default) }.textScale(.secondary)) == size(TepCore.Text("a").font(.title)))
    }

    @Test("A transition with an animation keeps it")
    func timedTransition() {
        #expect(AnyTransition(OpacityTransition().animation(.linear)) == AnyTransition.opacity.animation(.linear))
        #expect(AnyTransition(OpacityTransition().animation(.linear)) != AnyTransition.opacity)
    }

    @Test("Values and hints for screen readers are keys, as their labels are")
    func spokenKeys() throws {
        struct Counted: TepCore.View {
            var body: some TepCore.View {
                TepCore.Text(verbatim: "a").opacity(0.5).accessibilityLabel("\(1234) a").accessibilityValue("\(2345) b").accessibilityHint("\(3456) c")
                    .help("\(4567) d").navigationSubtitle("\(5678) e")
            }
        }
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(Counted().environment(\.locale, Locale(identifier: "de")))
        let all = backend.findWidgets { _ in true }.map(\.descriptor.properties)
        #expect(all.contains { $0.accessibilityLabel == "1.234 a" && $0.accessibilityValue == "2.345 b" && $0.accessibilityHint == "3.456 c" })
        #expect(all.contains { $0.helpText == "4.567 d" } && all.contains { $0.navigationSubtitle == "5.678 e" })
        withExtendedLifetime(reconciler) {}
    }

    @Test("What people chose for a table's columns is stored")
    func storedColumns() throws {
        let name = "columns-\(UUID().uuidString)", store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        @AppStorage("columns", store: store) var chosen: TableColumnCustomization<Row>
        #expect(chosen == TableColumnCustomization<Row>())
        chosen[visibility: "size"] = .hidden
        @AppStorage("columns", store: store) var again: TableColumnCustomization<Row>
        #expect(again[visibility: "size"] == .hidden && again[visibility: "name"] == .automatic)
    }

    @Test("A bar follows Foundation's progress until it is finished")
    func progress() async throws {
        let progress = Progress(totalUnitCount: 4)
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(ProgressView(progress))
        func shown() -> Double? { backend.findFirst(kind: .progress)?.descriptor.properties.doubleValue }
        #expect(shown() == 0)
        progress.completedUnitCount = 1
        for _ in 0..<100 where shown() != 0.25 {
            try await Task.sleep(for: .milliseconds(30))
            reconciler.flushIfNeeded()
        }
        #expect(shown() == 0.25)
        progress.completedUnitCount = 4
        for _ in 0..<100 where shown() != 1 {
            try await Task.sleep(for: .milliseconds(30))
            reconciler.flushIfNeeded()
        }
        #expect(shown() == 1)
    }
}
