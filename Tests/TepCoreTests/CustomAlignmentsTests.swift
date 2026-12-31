import Foundation
import Testing
@testable import TepCore

@Suite("Custom alignments") @MainActor
struct CustomAlignmentsTests {
    private enum Third: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.width / 3 }
    }
    private enum End: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[HorizontalAlignment.trailing] }
    }

    private enum Start: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[HorizontalAlignment.leading] }
    }

    /// Where `on` is moved to once the window has reported what it lays out. Like a window, this says each thing once.
    private func settledMove<V: View>(_ view: V, base: CGSize, on: CGSize) -> CGFloat? {
        let backend = MockBackend(autoFlush: false)
        backend.reportsLaidOutSizes = true
        backend.reportsPositions = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        func holds(_ handle: WidgetHandle, _ text: String) -> Bool {
            guard let widget = backend.widgets[handle] else { return false }
            return widget.descriptor.properties.text == text || widget.children.contains { holds($0, text) }
        }
        func measured() -> [MockBackend.WidgetRecord] {
            backend.findWidgets { $0.descriptor.properties.gestureKind == "geometry" }.sorted { $0.handle.rawValue < $1.handle.rawValue }
        }
        for widget in measured() { backend.layOut(widget.handle, size: holds(widget.handle, "base") ? base : on) }
        var placed: Set<WidgetHandle> = []
        for _ in 0..<4 {
            for widget in backend.widgets.values where widget.descriptor.properties.positionSources != nil && placed.insert(widget.handle).inserted {
                backend.place(widget.handle, at: CGPoint(x: 20, y: 20))
            }
            backend.drainFlushes()
        }
        return measured().filter { holds($0.handle, "on it") }.compactMap { $0.descriptor.properties.offsetX }.first.map { CGFloat($0) }
    }

    @Test("A background can lie before its view")
    func before() {
        let start = HorizontalAlignment(Start.self)
        let place = Alignment(horizontal: start, vertical: .top)
        let small = CGSize(width: 10, height: 6), base = CGSize(width: 30, height: 19)
        #expect(settledMove(Text(verbatim: "base").background(alignment: place) { Text(verbatim: "on it").alignmentGuide(start) { $0.width } }, base: base, on: small) == -10)
        #expect(settledMove(Text(verbatim: "base").background(alignment: place) {
            Text(verbatim: "on it").frame(width: 10, height: 6).alignmentGuide(start) { $0.width }.accessibilityIdentifier("before")
        }, base: base, on: small) == -10)
    }

    @Test("Alignments of the app's have a guide of their own")
    func guides() {
        let third = HorizontalAlignment(Third.self), end = HorizontalAlignment(End.self)
        let view = ViewDimensions(width: 90, height: 30)
        #expect(view[third] == 30 && view[end] == 90 && view[HorizontalAlignment.center] == 45)
        #expect(third == HorizontalAlignment(Third.self) && third != end && end != .trailing)
        // Where a host has to place something by it, it gets the nearest of its own.
        #expect(end.rawValue == "trailing" && third.rawValue == "center" && !HorizontalAlignment.leading.isCustom)
    }

    @Test("A stack moves its children by what their guides are short of the longest")
    func stack() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(VStack(alignment: HorizontalAlignment(Third.self)) {
            Text(verbatim: "wide")
            Text(verbatim: "narrow")
            Spacer()
        })
        func measured() -> [WidgetHandle] {
            backend.findWidgets { $0.descriptor.properties.gestureKind == "geometry" }.map(\.handle)
        }
        #expect(backend.findFirst(kind: .vStack)?.descriptor.properties.horizontalAlignment == .leading)
        try #require(measured().count == 2)
        let handles = measured().sorted { $0.rawValue < $1.rawValue }
        backend.layOut(handles[0], size: CGSize(width: 300, height: 20))
        backend.layOut(handles[1], size: CGSize(width: 90, height: 20))
        reconciler.flushIfNeeded()
        // A third of 300 is 100, and a third of 90 is 30.
        let moved = backend.findWidgets { $0.descriptor.kind == .group }.compactMap(\.descriptor.properties.padding?.leading)
        #expect(Set(moved) == [0, 70])
    }

    /// Lays the measured views out at these sizes, in the order they were made, and gives where each is moved to.
    private func moves<V: View>(_ view: V, _ sizes: [CGSize]) throws -> [CGSize] {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        func measured() -> [MockBackend.WidgetRecord] {
            backend.findWidgets { $0.descriptor.properties.gestureKind == "geometry" }.sorted { $0.handle.rawValue < $1.handle.rawValue }
        }
        try #require(measured().count == sizes.count)
        for (widget, size) in zip(measured(), sizes) { backend.layOut(widget.handle, size: size) }
        reconciler.flushIfNeeded()
        return measured().map { CGSize(width: $0.descriptor.properties.offsetX ?? 0, height: $0.descriptor.properties.offsetY ?? 0) }
    }

    @Test("An overlay goes where its guides meet those of the view, which stays")
    func overlay() throws {
        let place = Alignment(horizontal: HorizontalAlignment(Third.self), vertical: .bottom)
        let moved = try moves(
            Text(verbatim: "base").overlay(alignment: place) { Text(verbatim: "on it") },
            [CGSize(width: 300, height: 50), CGSize(width: 30, height: 20)])
        // Thirds of 300 and 30, and bottoms of 50 and 20.
        #expect(moved.contains(.zero) && moved.contains(CGSize(width: 90, height: 30)) && moved.allSatisfy { $0 == .zero || $0 == CGSize(width: 90, height: 30) })
        // One that is larger goes to the left and up.
        let larger = try moves(
            Text(verbatim: "base").overlay(alignment: place) { Text(verbatim: "on it") },
            [CGSize(width: 30, height: 20), CGSize(width: 300, height: 50)])
        #expect(larger.contains(.zero) && larger.contains(CGSize(width: -90, height: -30)) && larger.allSatisfy { $0 == .zero || $0 == CGSize(width: -90, height: -30) })
    }

    @Test("A guide of an overlay's own view, by its size, moves it")
    func overlayGuide() throws {
        let third = HorizontalAlignment(Third.self)
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        backend.reportsPositions = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Text(verbatim: "base").overlay(alignment: Alignment(horizontal: third, vertical: .top)) {
            Text(verbatim: "tag").alignmentGuide(third) { $0.width }
        })
        for _ in 0..<3 {
            for widget in backend.findWidgets(where: { $0.descriptor.properties.gestureKind == "geometry" }) {
                let isBase = widget.children.contains { backend.widgets[$0]?.descriptor.properties.text == "base" }
                backend.layOut(widget.handle, size: isBase ? CGSize(width: 300, height: 50) : CGSize(width: 10, height: 6))
                backend.place(widget.handle, at: CGPoint(x: 20, y: 20))
            }
            reconciler.flushIfNeeded()
        }
        let moved = backend.findWidgets { $0.descriptor.properties.offsetX != nil }.map { $0.descriptor.properties.offsetX }
        #expect(moved.contains(90), "moved: \(moved)")
    }

    @Test("A view tells the guides that it was given, also to a layout, and through padding")
    func explicitGuides() {
        final class Seen: @unchecked Sendable { var guides: [CGFloat?] = [], trailing: CGFloat? }
        struct Asking: Layout {
            let seen: Seen
            func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
                seen.guides = subviews.map { $0.dimensions(in: .unspecified)[explicit: HorizontalAlignment.leading] }
                return CGSize(width: 100, height: 100)
            }
            func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
                seen.trailing = subviews.last?.dimensions(in: .unspecified)[HorizontalAlignment.trailing]
                for view in subviews { view.place(at: bounds.origin, proposal: .unspecified) }
            }
        }
        let seen = Seen()
        Reconciler(backend: MockBackend(autoFlush: true)).mount(Asking(seen: seen) {
            Text(verbatim: "plain")
            Text(verbatim: "one").alignmentGuide(.leading) { _ in 7 }
            Text(verbatim: "in padding").alignmentGuide(.leading) { _ in 7 }.padding(.leading, 20)
            Text(verbatim: "from another").alignmentGuide(.leading) { _ in 7 }.alignmentGuide(.trailing) { ($0[explicit: .leading] ?? 0) + 1 }
        })
        #expect(seen.guides == [nil, 7, 27, 7] && seen.trailing == 8)
    }

    @Test("The cells of a grid and of a row line up by the app's guides")
    func grid() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        func place(_ sizes: [CGSize]) -> [EdgeInsets] {
            func cells() -> [MockBackend.WidgetRecord] {
                backend.findWidgets { $0.descriptor.properties.gestureKind == "geometry" }.sorted { $0.handle.rawValue < $1.handle.rawValue }
            }
            for (widget, size) in zip(cells(), sizes) { backend.layOut(widget.handle, size: size) }
            reconciler.flushIfNeeded()
            return cells().map { cell in
                backend.widgets.values.first { $0.children == [cell.handle] && $0.descriptor.properties.padding != nil }?.descriptor.properties.padding ?? EdgeInsets()
            }
        }
        reconciler.mount(Grid(alignment: Alignment(horizontal: HorizontalAlignment(Third.self), vertical: .top)) {
            GridRow { Text(verbatim: "a"); Text(verbatim: "b") }
            GridRow { Text(verbatim: "c"); Text(verbatim: "d") }
        })
        #expect(backend.findFirst(kind: .grid)?.descriptor.properties.alignment == .topLeading)
        let moved = place([30, 90, 60, 60].map { CGSize(width: $0, height: 20) })
        #expect(moved.map(\.leading) == [10, 0, 0, 10] && moved.allSatisfy { $0.top == 0 })
    }

    @Test("A Layout stack uses the app's alignment, too")
    func layoutStack() throws {
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(VStackLayout(alignment: HorizontalAlignment(Third.self)) { Text(verbatim: "a"); Text(verbatim: "b") })
        #expect(backend.findFirst(kind: .vStack)?.descriptor.properties.horizontalAlignment == .leading)
    }
}
