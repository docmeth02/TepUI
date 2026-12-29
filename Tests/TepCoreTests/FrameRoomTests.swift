import Foundation
import Testing
@testable import TepCore

@Suite("Padding inside a frame leaves less room")
@MainActor
struct FrameRoomTests {
    private struct Fill: TepCore.Layout {
        let seen: Seen
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            seen.size = CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
            return seen.size
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
    }
    private final class Seen: @unchecked Sendable { var size = CGSize.zero }

    private func mount(_ view: some View) -> MockBackend {
        let backend = MockBackend(autoFlush: true)
        Reconciler(backend: backend).mount(view)
        return backend
    }

    @Test("A GeometryReader, a canvas and a layout know it")
    func room() {
        let seen = Seen(), padding = EdgeInsets(top: 10, leading: 40, bottom: 20, trailing: 30)
        let left = CGSize(width: 130, height: 70), whole = CGSize(width: 200, height: 100)
        _ = mount(GeometryReader { proxy in let _ = seen.size = proxy.size; Text("a") }.padding(padding).frame(width: 200, height: 100))
        #expect(seen.size == left)
        // Around the frame it takes nothing away.
        _ = mount(GeometryReader { proxy in let _ = seen.size = proxy.size; Text("a") }.frame(width: 200, height: 100).padding(padding))
        #expect(seen.size == whole)
        _ = mount(Canvas { _, size in seen.size = size }.padding(padding).frame(width: 200, height: 100))
        #expect(seen.size == left)
        _ = mount(Fill(seen: seen) { Text("a") }.padding(padding).frame(width: 200, height: 100))
        #expect(seen.size == left)
    }

    @Test("ViewThatFits takes what fits beside the padding")
    func choice() {
        func texts(_ padding: CGFloat) -> [String] {
            mount(ViewThatFits(in: .horizontal) { Text("long").frame(width: 150); Text("short") }.padding(padding).frame(width: 200, height: 50))
                .widgets.values.filter { $0.descriptor.kind == .text }.compactMap(\.descriptor.properties.text)
        }
        #expect(texts(10) == ["long"] && texts(40) == ["short"])
    }

    @Test("ViewThatFits counts a frame with its ideal width and height")
    func idealChoice() {
        func texts(_ axes: Axis.Set, @ViewBuilder _ content: () -> some View) -> [String] {
            mount(ViewThatFits(in: axes, content: content).frame(width: 100, height: 60))
                .widgets.values.filter { $0.descriptor.kind == .text }.compactMap(\.descriptor.properties.text)
        }
        let line = String(repeating: "many words ", count: 10)
        #expect(texts(.horizontal) { Text(line).frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity); Text("short") } == [line])
        #expect(texts(.horizontal) { Text("a").frame(idealWidth: 150); Text("short") } == ["short"])
        #expect(texts(.horizontal) { Text(line).frame(minWidth: 150, idealWidth: 0); Text("short") } == ["short"])
        #expect(texts(.vertical) { Text("a").frame(idealHeight: 90); Text("short") } == ["short"])
    }

    /// Columns as wide as the widest view's ideal width, or as the room offered allows.
    private struct Columns: TepCore.Layout {
        func column(_ width: CGFloat?, _ subviews: Subviews) -> CGFloat {
            width.map { ($0 - 10) / 2 } ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        }
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let column = column(proposal.width, subviews)
            return CGSize(width: 2 * column + 10, height: subviews.map { $0.sizeThatFits(.init(width: column, height: nil)).height }.max() ?? 0)
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for (index, view) in subviews.enumerated() {
                view.place(at: CGPoint(x: CGFloat(index) * (bounds.width + 10) / 2, y: 0), proposal: .init(width: column(bounds.width, subviews), height: nil))
            }
        }
    }

    /// The padding is taken off once: inside of the frame it takes room, outside of it none. What the host reports doesn't count.
    @Test("ViewThatFits with a frame and padding", arguments: [Axis.Set.horizontal, .vertical])
    func fitsWithAFrameAndPadding(axes: Axis.Set) {
        func shown(_ side: CGFloat, isPaddingInside: Bool) -> [String] {
            let fits = ViewThatFits(in: axes) { Text("large").frame(width: 100, height: 100); Text("small") }
            let backend = MockBackend(autoFlush: true)
            let reconciler = Reconciler(backend: backend)
            reconciler.mount(isPaddingInside ? AnyView(fits.padding(16).frame(width: side, height: side)) : AnyView(fits.frame(width: side, height: side).padding(16)))
            for wrapper in backend.widgets.values where wrapper.descriptor.properties.gestureKind == "proposal" {
                backend.layOut(wrapper.handle, size: CGSize(width: 40, height: 40))
            }
            reconciler.flushIfNeeded()
            return backend.widgets.values.compactMap(\.descriptor.properties.text)
        }
        #expect(shown(132, isPaddingInside: true) == ["large"] && shown(130, isPaddingInside: true) == ["small"])
        #expect(shown(100, isPaddingInside: false) == ["large"] && shown(98, isPaddingInside: false) == ["small"])
    }

    @Test("ViewThatFits asks a custom layout for its ideal size")
    func layoutChoice() {
        let box = Text("x").frame(width: 60, height: 40)
        func takesFirst(_ width: CGFloat, _ height: CGFloat, _ axes: Axis.Set = .horizontal, @ViewBuilder _ first: () -> some View) -> Bool {
            mount(ViewThatFits(in: axes) { first(); Text("under") }.frame(width: width, height: height))
                .widgets.values.allSatisfy { $0.descriptor.properties.text != "under" }
        }
        func isBeside(_ width: CGFloat, _ axes: Axis.Set = .horizontal, height: CGFloat = 100) -> Bool {
            takesFirst(width, height, axes) { Columns { box; box } }
        }
        // Twice 60, and 10 between them.
        #expect(isBeside(130) && !isBeside(128))
        #expect(isBeside(100, .vertical, height: 40) && !isBeside(100, .vertical, height: 38))
        #expect(isBeside(130, [.horizontal, .vertical], height: 40) && !isBeside(130, [.horizontal, .vertical], height: 38))
        // In a stack, and with room around it.
        func isInStack(_ width: CGFloat) -> Bool {
            takesFirst(width, 100) { HStack(spacing: 5) { box; Columns { box; box }.padding(.horizontal, 10) } }
        }
        #expect(isInStack(215) && !isInStack(213))
        // It answers for the frame it is in, and the frame's limits count.
        #expect(takesFirst(100, 50) { Columns { box; box }.frame(maxWidth: 90) } && !takesFirst(100, 50) { Columns { box; box }.frame(maxWidth: 110) })
        #expect(takesFirst(100, 30, .vertical) { Columns { box; box }.frame(maxHeight: 25) })
        #expect(takesFirst(100, 50) { Columns { box; box }.frame(width: 90) } && !takesFirst(140, 50) { Columns { box; box }.frame(minWidth: 150) })
        // One that fills whatever it is offered says what it needs when it isn't offered any.
        let seen = Seen()
        #expect(takesFirst(100, 50) { Fill(seen: seen) { box } })
        // A placed view needs its own room.
        #expect(takesFirst(70, 50) { box.position(x: 5, y: 5) } && !takesFirst(50, 50) { box.position(x: 5, y: 5) })
    }
}
