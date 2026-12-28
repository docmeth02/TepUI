import Foundation
@testable import TepCore
import Testing

/// Stacks its children in a column at the full offered width, the way page layouts do.
private struct ColumnLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.width ?? 100
        let height = subviews.reduce(CGFloat(0)) { $0 + $1.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var y = bounds.minY
        for subview in subviews {
            let offer = ProposedViewSize(width: bounds.width, height: nil)
            subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: offer)
            y += subview.sizeThatFits(offer).height
        }
    }
}

/// Puts its view in the middle, or in the middle of the last third if it is no taller there.
private struct NoteLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        CGSize(width: proposal.width ?? 100, height: 60)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let whole = ProposedViewSize(width: bounds.width, height: nil), third = ProposedViewSize(width: bounds.width / 3, height: nil)
        let fits = subviews[0].sizeThatFits(third).height <= subviews[0].sizeThatFits(whole).height
        subviews[0].place(at: CGPoint(x: fits ? bounds.width * 5 / 6 : bounds.midX, y: 0), anchor: .top, proposal: fits ? third : whole)
    }
}

@Suite("Measured layout")
@MainActor
struct MeasuredLayoutTests {
    @Test("A view narrower than its proposal is placed by its own size, and a layout that compares two widths settles",
          arguments: [(50.0, 475.0), (320, 140)])
    func aNarrowViewIsPlacedByItsOwnWidth(width: Double, x: Double) throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(NoteLayout { Text("Note") })
        func record(_ kind: WidgetKind) throws -> MockBackend.WidgetRecord {
            try #require(backend.widgets.values.first { $0.descriptor.kind == kind && (kind == .text || $0.descriptor.properties.gestureKind == "geometry") })
        }
        var places: [Double?] = []
        for _ in 0..<12 {
            let room = try record(.group).descriptor.properties.frame?.width
            // A host wraps the text in a slot of a set width, and reports the width of the slot.
            let isWrapped = room.map { $0 < width } ?? false
            backend.layOut(try record(.group).handle, size: CGSize(width: room ?? width, height: isWrapped ? 40 : 20))
            backend.layOut(try record(.zStack).handle, size: CGSize(width: 600, height: 60))
            reconciler.flushIfNeeded()
            places.append(try record(.text).descriptor.properties.offsetX)
        }
        #expect(places.suffix(8).allSatisfy { $0 == x }, "\(places)")
    }

    private struct Page: View {
        var body: some View {
            ColumnLayout {
                Text("Top")
                Text("Bottom")
            }
        }
    }

    @Test("A custom Layout's subview slots ask the host for their content's ideal height")
    func slotsMeasureIdealHeight() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Page())
        let slots = backend.widgets.values.filter {
            $0.descriptor.kind == .group && $0.descriptor.properties.gestureKind == "geometry"
        }
        #expect(slots.count == 2)
        #expect(slots.allSatisfy { $0.descriptor.properties.measuresIdealHeight == true })
        // The container is not a slot: it is laid out at the height the layout computed.
        let container = try #require(backend.widgets.values.first { $0.descriptor.kind == .zStack && $0.descriptor.properties.gestureKind == "geometry" })
        #expect(container.descriptor.properties.measuresIdealHeight == nil)
    }

    @Test("A custom Layout lays out again with the sizes its host reports")
    func layoutUsesReportedSizes() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Page())

        func record(_ text: String) throws -> MockBackend.WidgetRecord {
            try #require(backend.widgets.values.first { $0.descriptor.properties.text == text })
        }
        func slot(of text: String) throws -> MockBackend.WidgetRecord {
            let handle = try record(text).handle
            return try #require(backend.widgets.values.first {
                $0.descriptor.properties.gestureKind == "geometry" && $0.descriptor.kind == .group && $0.children.contains(handle)
            })
        }
        let container = try #require(backend.widgets.values.first { $0.descriptor.kind == .zStack && $0.descriptor.properties.gestureKind == "geometry" })

        // Before any report the container already fills the offered width (a width fixed from
        // the estimate would only be reported back).
        #expect(container.descriptor.properties.frame?.width == nil)
        #expect(container.descriptor.properties.frame?.maxWidth == .infinity)
        // Nor does it show, with its children only placed by guess.
        func containerOpacity() -> Double? { backend.widgets[container.handle]?.descriptor.properties.opacity }
        #expect(containerOpacity() == 0)

        // The host lays the container out 600 wide and the first child 90 tall at that width.
        backend.layOut(container.handle, size: CGSize(width: 600, height: 400))
        reconciler.flushIfNeeded()
        // A slot has no width until its child has reported its natural size.
        #expect(try slot(of: "Top").descriptor.properties.frame?.width == nil)
        backend.layOut(try slot(of: "Top").handle, size: CGSize(width: 40, height: 20))
        backend.layOut(try slot(of: "Bottom").handle, size: CGSize(width: 60, height: 20))
        reconciler.flushIfNeeded()
        #expect(try slot(of: "Top").descriptor.properties.frame?.width == 600)
        backend.layOut(try slot(of: "Top").handle, size: CGSize(width: 600, height: 90))
        backend.layOut(try slot(of: "Bottom").handle, size: CGSize(width: 600, height: 30))
        reconciler.flushIfNeeded()

        #expect(try record("Bottom").descriptor.properties.offsetY == 90)
        #expect(containerOpacity() != 0)
        let laidOut = try #require(backend.widgets[container.handle])
        #expect(laidOut.descriptor.properties.frame?.height == 120)
        #expect(laidOut.descriptor.properties.frame?.maxWidth == .infinity)
    }

    /// Its text changes by itself, not its size.
    private struct Toggling: View {
        @State private var isOn = false
        var body: some View {
            Button(isOn ? "on" : "off") { isOn.toggle() }.frame(width: 40, height: 20)
        }
    }

    @Test("In a frame with a greatest width, a layout is as wide as its answer, and its views aren't moved", arguments: [0, 10])
    func aGreatestWidth(padding: Double) throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(ColumnLayout { Text("Top") }.padding(CGFloat(padding)).frame(maxWidth: 200))
        let container = try #require(backend.widgets.values.first { $0.descriptor.kind == .zStack && $0.descriptor.properties.gestureKind == "geometry" }).handle
        // As it was before the frame was known.
        backend.layOut(container, size: CGSize(width: 420, height: 40))
        reconciler.flushIfNeeded()
        #expect(backend.widgets[container]?.descriptor.properties.frame?.width == 200)
        #expect(backend.widgets.values.allSatisfy { ($0.descriptor.properties.offsetX ?? 0) == 0 })
    }

    @Test("A view that changes by itself stays where a layout placed it")
    func placedViewUpdates() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Toggling().position(x: 100, y: 50))
        func button() throws -> MockBackend.WidgetRecord { try #require(backend.findFirst(kind: .button)) }
        #expect(try button().descriptor.properties.offsetX == 80)
        backend.tap(try button().handle)
        #expect(try button().descriptor.properties.title == "on")
        #expect(try button().descriptor.properties.offsetX == 80 && button().descriptor.properties.offsetY == 40)
    }

    @Test("A view's own offset is added to where a layout places it, once")
    func placedOffset() throws {
        struct Moving: View {
            @State private var x = 100.0
            var body: some View {
                VStack {
                    Button("move") { x += 10 }
                    Color.red.frame(width: 40, height: 20).offset(x: 5, y: 7).position(x: x, y: 50)
                }
            }
        }
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Moving())
        func placed() throws -> WidgetProperties { try #require(backend.widgets.values.first { $0.descriptor.properties.offsetX != nil }).descriptor.properties }
        #expect(try placed().offsetX == 85 && placed().offsetY == 47)
        for x in [95.0, 105.0] {
            backend.tap(try #require(backend.findFirst(kind: .button)).handle)
            #expect(try placed().offsetX == x && placed().offsetY == 47)
        }
    }

    @Test("A view of a fixed size is positioned at once, and not again for the sizes that the host reports")
    func positionOfFixedSize() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Color.red.frame(width: 40, height: 20).position(x: 100, y: 50))
        let placed = try #require(backend.widgets.values.first { $0.descriptor.properties.offsetX != nil })
        #expect(placed.descriptor.properties.offsetX == 80 && placed.descriptor.properties.offsetY == 40)
        #expect(backend.widgets.values.allSatisfy { $0.descriptor.properties.opacity != 0 })
        reconciler.flushIfNeeded()
        let before = reconciler.evaluationCount
        let reporting = backend.findWidgets { $0.descriptor.properties.gestureKind == "geometry" }
        // Only the space it is in. The view itself has nothing to report.
        #expect(reporting.count == 1)
        for (index, widget) in reporting.enumerated() {
            backend.layOut(widget.handle, size: widget.descriptor.kind == .zStack ? CGSize(width: 600 + index, height: 400) : CGSize(width: 40, height: 20))
        }
        reconciler.flushIfNeeded()
        #expect(reconciler.evaluationCount == before)
    }

    /// Its size changes by itself, without anything around it.
    private struct Growing: View {
        var isFixed = true
        @State private var isLarge = false
        var body: some View {
            Button("grow") { isLarge.toggle() }.frame(width: isFixed ? (isLarge ? 60 : 40) : nil, height: isFixed ? 20 : nil)
        }
    }

    @Test("A view of a fixed size that gets another one by itself stays centered on its point", arguments: [false, true])
    func positionOfGrowingSize(reports: Bool) throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = reports
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Growing().position(x: 100, y: 50))
        func button() throws -> MockBackend.WidgetRecord { try #require(backend.findFirst(kind: .button)) }
        #expect(try button().descriptor.properties.offsetX == 80)
        for x in [70.0, 80.0] {
            backend.tap(try button().handle)
            reconciler.flushIfNeeded()
            #expect(try button().descriptor.properties.offsetX == x && button().descriptor.properties.offsetY == 40)
        }
    }

    @Test("A view of a fixed size on a point is left alone when the window gets another size")
    func positionInResizedWindow() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.setViewportSize(CGSize(width: 800, height: 600))
        reconciler.mount(Color.red.frame(width: 40, height: 20).position(x: 100, y: 50))
        let space = try #require(backend.findFirst(kind: .zStack)).handle
        backend.layOut(space, size: CGSize(width: 800, height: 600))
        reconciler.flushIfNeeded()
        let evaluations = reconciler.evaluationCount, passes = reconciler.renderPassCount
        reconciler.setViewportSize(CGSize(width: 900, height: 700))
        backend.layOut(space, size: CGSize(width: 900, height: 700))
        reconciler.flushIfNeeded()
        #expect(reconciler.evaluationCount == evaluations)
        #expect(reconciler.renderPassCount == passes)
    }

    @Test("Several views at one position are each centered on it by their own size")
    func positionOfSeveralViews() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Group {
            Color.red.frame(width: 40, height: 20)
            Color.blue.frame(width: 80, height: 60)
        }.position(x: 100, y: 50))
        backend.layOut(try #require(backend.findFirst(kind: .zStack)).handle, size: CGSize(width: 800, height: 600))
        for slot in backend.findWidgets(where: { $0.descriptor.properties.measuresIdealHeight == true }) {
            let child = try #require(slot.children.first)
            let frame = try #require(backend.widgets[child]?.descriptor.properties.frame)
            backend.layOut(slot.handle, size: CGSize(width: frame.width ?? 0, height: frame.height ?? 0))
        }
        reconciler.flushIfNeeded()
        let placed = backend.findWidgets { $0.descriptor.properties.offsetX != nil }.map(\.descriptor.properties)
        #expect(Set(placed.map { [$0.offsetX ?? 0, $0.offsetY ?? 0] }) == [[80, 40], [60, 20]])
    }

    @Test("A positioned view that loses its fixed size is measured from then on")
    func positionWithoutFixedSizeAnyMore() throws {
        struct Loosening: View {
            @State private var isFixed = true
            var body: some View {
                VStack {
                    Button("loosen") { isFixed.toggle() }
                    Growing(isFixed: isFixed).position(x: 100, y: 50)
                }
            }
        }
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Loosening())
        func button(_ title: String) throws -> MockBackend.WidgetRecord { try #require(backend.findWidgets { $0.descriptor.properties.title == title }.first) }
        func placed() throws -> MockBackend.WidgetRecord { try button("grow") }
        func slots() -> [MockBackend.WidgetRecord] { backend.findWidgets { $0.descriptor.properties.measuresIdealHeight == true } }
        let shown = try placed().handle
        #expect(slots().isEmpty)
        #expect(try placed().descriptor.properties.offsetX == 80)
        backend.tap(try button("loosen").handle)
        let slot = try #require(slots().first)
        // The same widget, now in the slot, and the slot in its place.
        #expect(try placed().handle == shown)
        #expect(slot.children == [shown])
        let space = try #require(backend.findFirst(kind: .zStack))
        #expect(space.children == [slot.handle])
        backend.layOut(slot.handle, size: CGSize(width: 60, height: 30))
        reconciler.flushIfNeeded()
        #expect(try placed().descriptor.properties.offsetX == 70 && placed().descriptor.properties.offsetY == 35)
        // Fixed again, it keeps the slot, and is centered by its size.
        backend.tap(try button("loosen").handle)
        reconciler.flushIfNeeded()
        #expect(slots().count == 1)
        #expect(try placed().descriptor.properties.offsetX == 80 && placed().descriptor.properties.offsetY == 40)
        backend.tap(try placed().handle)
        reconciler.flushIfNeeded()
        #expect(try placed().descriptor.properties.offsetX == 70)
    }

    @Test("A view of another size is positioned by the size that the host reports")
    func positionOfMeasuredSize() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Text("a text").position(x: 100, y: 50))
        func record(_ kind: WidgetKind) throws -> MockBackend.WidgetRecord { try #require(backend.findWidgets { $0.descriptor.kind == kind }.first) }
        #expect(try record(.zStack).descriptor.properties.opacity == 0)
        backend.layOut(try record(.zStack).handle, size: CGSize(width: 600, height: 400))
        backend.layOut(try record(.group).handle, size: CGSize(width: 60, height: 30))
        reconciler.flushIfNeeded()
        #expect(try record(.text).descriptor.properties.offsetX == 70 && record(.text).descriptor.properties.offsetY == 35)
        #expect(try record(.zStack).descriptor.properties.opacity != 0)
    }

    @Test("On a host that never reports sizes, slots take the proposed width at once")
    func slotsTakeProposedWidthWithoutReports() {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Page())
        reconciler.flushIfNeeded()
        let slots = backend.widgets.values.filter { $0.descriptor.properties.measuresIdealHeight == true }
        #expect(slots.count == 2)
        #expect(slots.allSatisfy { $0.descriptor.properties.frame?.width != nil })
        // Nothing better is coming, so the layout shows from the start.
        #expect(backend.widgets.values.allSatisfy { $0.descriptor.properties.opacity != 0 })
    }

    /// Chips left to right, on a new row when the next does not fit.
    private struct FlowLayout: Layout {
        func rows(_ subviews: Subviews, _ width: CGFloat) -> [(index: Int, x: CGFloat, y: CGFloat, size: CGSize)] {
            var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
            return subviews.enumerated().map { index, subview in
                let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
                if x > 0, x + size.width > width { x = 0; y += height + 8; height = 0 }
                defer { x += size.width + 8; height = max(height, size.height) }
                return (index, x, y, size)
            }
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
            let placed = rows(subviews, proposal.width ?? 1_000)
            return CGSize(width: proposal.width ?? 1_000, height: placed.map { $0.y + $0.size.height }.max() ?? 0)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
            for chip in rows(subviews, bounds.width) {
                subviews[chip.index].place(at: CGPoint(x: chip.x, y: chip.y), anchor: .topLeading, proposal: ProposedViewSize(chip.size))
            }
        }
    }

    private struct Chips: View {
        @State var first = "One"
        var body: some View {
            FlowLayout {
                Text(first)
                Text("Two")
                Text("Three")
            }
            Button("Change") { first = "One, longer" }
        }
    }

    /// Plays the host: every slot takes its set width, or its text's natural one, until nothing changes.
    private func settle(_ backend: MockBackend, _ reconciler: Reconciler, container: CGFloat, natural: [String: CGFloat]) throws {
        let host = try #require(backend.widgets.values.first { $0.descriptor.kind == .zStack && $0.descriptor.properties.gestureKind == "geometry" })
        backend.layOut(host.handle, size: CGSize(width: container, height: 100))
        for _ in 0..<6 {
            for slot in backend.widgets.values where slot.descriptor.properties.measuresIdealHeight == true {
                let text = slot.children.compactMap { backend.widgets[$0]?.descriptor.properties.text }.first ?? ""
                let width = slot.descriptor.properties.frame?.width.map { CGFloat($0) } ?? min(natural[text] ?? 0, container)
                backend.layOut(slot.handle, size: CGSize(width: width, height: 30))
            }
            reconciler.flushIfNeeded()
        }
    }

    private func origin(_ text: String, _ backend: MockBackend) throws -> CGPoint {
        let properties = try #require(backend.widgets.values.first { $0.descriptor.properties.text == text }).descriptor.properties
        return CGPoint(x: properties.offsetX ?? 0, y: properties.offsetY ?? 0)
    }

    @Test("A wrapping Layout's subviews keep their natural widths, and share a row when they fit")
    func wrappingLayoutKeepsNaturalWidths() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Chips())
        let natural: [String: CGFloat] = ["One": 100, "One, longer": 190, "Two": 80, "Three": 120]

        try settle(backend, reconciler, container: 400, natural: natural)
        #expect(try origin("Two", backend) == CGPoint(x: 108, y: 0))
        #expect(try origin("Three", backend) == CGPoint(x: 196, y: 0))

        // Narrower, the last wraps; wide again, it returns.
        try settle(backend, reconciler, container: 250, natural: natural)
        #expect(try origin("Three", backend) == CGPoint(x: 0, y: 38))
        try settle(backend, reconciler, container: 400, natural: natural)
        #expect(try origin("Three", backend) == CGPoint(x: 196, y: 0))

        // New text is measured again rather than kept at the old width.
        let button = try #require(backend.widgets.values.first { $0.descriptor.kind == .button })
        backend.tap(button.handle)
        reconciler.flushIfNeeded()
        try settle(backend, reconciler, container: 400, natural: natural)
        #expect(try origin("Two", backend) == CGPoint(x: 198, y: 0))
        #expect(try origin("Three", backend) == CGPoint(x: 0, y: 38))
    }

    /// Children in a row at their ideal widths, squeezed evenly when those do not fit.
    private struct SqueezeRow: Layout {
        func widths(_ subviews: Subviews, _ width: CGFloat) -> [CGFloat] {
            let ideals = subviews.map { $0.sizeThatFits(.unspecified).width }
            let total = ideals.reduce(0, +)
            if total > width { return ideals.map { $0 * width / total } }
            return ideals.enumerated().map { $0.offset == 0 ? $0.element + width - total : $0.element }
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
            CGSize(width: proposal.width ?? 1_000, height: 40)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
            var x: CGFloat = 0
            for (subview, width) in zip(subviews, widths(subviews, bounds.width)) {
                subview.place(at: CGPoint(x: x, y: 0), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: 40))
                x += width
            }
        }
    }

    private struct SearchRow: View {
        var body: some View {
            SqueezeRow {
                HStack {
                    TextField("Name", text: .constant(""))
                    Text("Find")
                }
                Text("Choice")
            }
        }
    }

    @Test("A view that stretches leaves its neighbor in a custom Layout its natural width")
    func stretchingViewLeavesItsNeighborRoom() throws {
        let backend = MockBackend(autoFlush: true)
        backend.reportsLaidOutSizes = true
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(SearchRow())
        for _ in 0..<6 {
            for widget in backend.widgets.values where widget.descriptor.properties.gestureKind == "geometry" {
                let properties = widget.descriptor.properties
                let natural: Double
                if properties.measuresIdealHeight != true {
                    natural = 600
                } else {
                    let inside = widget.children.first.flatMap { backend.widgets[$0] }
                    natural = inside?.descriptor.properties.text == "Choice" ? 90 : 600
                }
                backend.layOut(widget.handle, size: CGSize(width: properties.frame?.width ?? natural, height: 40))
            }
            reconciler.flushIfNeeded()
        }
        let widths = backend.widgets.values.filter { $0.descriptor.properties.measuresIdealHeight == true }
            .compactMap { $0.descriptor.properties.frame?.width }.sorted()
        #expect(widths == [90, 510])
    }

    @Test("GeometryReader reports the size it was laid out at, not the window's")
    func geometryReaderUsesReportedSize() throws {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(GeometryReader { proxy in Text("Width \(Int(proxy.size.width))") })

        let reader = try #require(backend.widgets.values.first { $0.descriptor.kind == .group && $0.descriptor.properties.gestureKind == "geometry" })
        #expect(reader.descriptor.properties.frame?.maxWidth == .infinity)
        backend.layOut(reader.handle, size: CGSize(width: 939, height: 600))
        reconciler.flushIfNeeded()
        #expect(backend.widgets.values.contains { $0.descriptor.properties.text == "Width 939" })
    }
}
