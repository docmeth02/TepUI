import Foundation
import Testing
@testable import TepAndroid
@testable import TepCore

/// Answers a layout's questions as an Android device does: sizes first, then answers, each only when it is new.
@MainActor
private final class Phone {
    let backend = ComposeBackend()
    var told: [WidgetHandle: CGSize] = [:]
    /// How much wider a view is laid out than it says it wants to be: hosts round both, in ways of their own.
    var rounding = 0.0
    var answers: [WidgetHandle: [AskedSize: CGSize]] = [:]

    private func only(_ handle: WidgetHandle) -> WidgetProperties? {
        backend.children(of: handle).first.flatMap { backend.liveWidgets[$0]?.properties.text == nil ? only($0) : backend.liveWidgets[$0]?.properties }
    }

    /// One pass; whether there was news.
    func layOut(_ reconciler: Reconciler) -> Bool {
        var sizes: [(WidgetHandle, CGSize)] = [], news: [(WidgetHandle, AskedSize, CGSize)] = []
        for (layout, widget) in backend.liveWidgets where widget.kind == .zStack && widget.properties.gestureKind == "geometry" {
            let room = min(widget.properties.frame?.maxWidth ?? 300, 300)
            sizes.append((layout, CGSize(width: room, height: 0)))
            for slot in backend.children(of: layout) {
                guard let properties = backend.liveWidgets[slot]?.properties, let text = only(slot)?.text else { continue }
                let wide = 8 * Double(text.count), offered = min(properties.frame?.width ?? room, room)
                // Its lines end between words, a little before the end of the room.
                let across = properties.frame?.width != nil ? offered : wide <= offered ? wide + rounding : offered * 0.75
                func height(_ width: Double) -> Double { (wide / max(width, 1)).rounded(.up) * 20 }
                sizes.append((slot, CGSize(width: across, height: height(across))))
                for asked in properties.askedSizes ?? [] {
                    let own = min(wide, asked.width ?? wide)
                    news.append((slot, asked, CGSize(width: own, height: height(own))))
                }
            }
        }
        var isNew = false
        for (handle, size) in sizes where told[handle] != size {
            (told[handle], isNew) = (size, true)
            backend.dispatchGeometryChange(handle: handle, size: size)
        }
        for (handle, asked, size) in news where answers[handle]?[asked] != size {
            answers[handle, default: [:]][asked] = size
            isNew = true
            backend.answerHandlers[handle]?(asked, size)
        }
        reconciler.flushIfNeeded()
        return isNew
    }

    func settle(_ reconciler: Reconciler) {
        for _ in 0..<40 where layOut(reconciler) {}
    }
}

@MainActor
@Suite("A layout of the app in a row, on Android")
struct LayoutInRowTests {
    private struct Side: Layout {
        func places(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
            var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
            var origins: [CGPoint] = []
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                if x > 0, x + size.width > width { (x, y, line) = (0, y + line + 10, 0) }
                origins.append(CGPoint(x: x, y: y))
                x += size.width + 10
                widest = max(widest, x - 10)
                line = max(line, size.height)
            }
            return (CGSize(width: widest, height: y + line), origins)
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            places(proposal.width ?? .infinity, subviews).size
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for (subview, origin) in zip(subviews, places(bounds.width, subviews).origins) {
                subview.place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(subview.sizeThatFits(.unspecified)))
            }
        }
    }

    private final class Words: TepCore.ObservableObject { @TepCore.Published var first = "row" }

    private struct Row: View {
        @TepCore.ObservedObject var words: Words
        var body: some View {
            HStack(spacing: 0) {
                Side { Text(words.first); Text("two") }
                Color.green.frame(height: 20)
            }
        }
    }

    @Test("It grows and shrinks with its text, also where a host rounds sizes", arguments: [0.0, 1])
    func grows(rounding: Double) throws {
        let phone = Phone(), words = Words()
        phone.rounding = rounding
        let reconciler = Reconciler(backend: phone.backend)
        reconciler.mount(Row(words: words))
        defer { reconciler.unmount() }
        for text in ["row", "much longer", "a", "much longer still"] {
            words.first = text
            reconciler.flushIfNeeded()
            phone.settle(reconciler)
            let layout = try #require(phone.backend.liveWidgets.first { $0.value.kind == .zStack && $0.value.properties.gestureKind == "geometry" })
            #expect(layout.value.properties.frame?.maxWidth == 8 * Double(text.count + 3) + 10, "\(text)")
            let slots = phone.backend.children(of: layout.key).compactMap { phone.backend.liveWidgets[$0]?.properties }
            #expect((slots.first?.frame?.width ?? .infinity) >= 8 * Double(text.count), "'\(text)' has the width for one line")
            #expect(!phone.backend.liveWidgets.values.contains { ($0.properties.offsetY ?? 0) > 0.5 }, "'\(text)' and 'two' are beside one another")
        }
    }
}
