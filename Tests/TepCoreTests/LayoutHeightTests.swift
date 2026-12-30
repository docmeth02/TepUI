import Foundation
@testable import TepCore
import Testing

/// A row at the bottom, and a view that has the height that leaves.
struct FillOverRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let row = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height
        return CGSize(width: proposal.width ?? 100, height: proposal.height ?? row + 40)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let row = subviews[1].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height - row))
        subviews[1].place(at: CGPoint(x: 0, y: bounds.height - row), proposal: ProposedViewSize(width: bounds.width, height: row))
    }
}

/// Views in a column, each with the height it was measured at.
private struct Column: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height }
        return CGSize(width: proposal.width ?? 100, height: heights.reduce(0, +))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var y: CGFloat = 0
        for view in subviews {
            let height = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            view.place(at: CGPoint(x: 0, y: y), proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height
        }
    }
}

/// As high as its view, but no higher than a share of what it is offered.
struct AtMost: Layout {
    var share = 1.0
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let ideal = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height
        return CGSize(width: proposal.width ?? 100, height: min(ideal, proposal.height.map { $0 * share } ?? ideal))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// A view with a square in it, as large as the row under it leaves room for. What is around the square it learns from the view's
/// height when it is offered none.
struct SquareOverRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let row = subviews[1].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        let around = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: 0)).height
        let side = min(bounds.width, bounds.height - row - around)
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: around + side))
        subviews[0].place(at: CGPoint(x: bounds.midX, y: 0), anchor: .top, proposal: ProposedViewSize(size))
        subviews[1].place(at: CGPoint(x: 0, y: size.height), proposal: ProposedViewSize(width: bounds.width, height: row))
    }
}

@MainActor private var evaluations = 0

private struct Counted: View {
    let text: String
    var body: some View {
        evaluations += 1
        return Text(text)
    }
}

private struct Changing: View {
    @State private var row = "Row"
    var body: some View {
        FillOverRow { Counted(text: "Fill"); Counted(text: row) }
        Button("Change") { row = "New row" }
    }
}

@Suite("Heights in custom layouts", .serialized)
@MainActor
struct LayoutHeightTests {
    private let backend = MockBackend(autoFlush: true)
    private let reconciler: Reconciler

    init() {
        backend.reportsLaidOutSizes = true
        backend.offersHeightsToLayouts = true
        reconciler = Reconciler(backend: backend)
    }

    private var container: WidgetProperties? {
        backend.widgets.values.first { $0.descriptor.kind == .zStack && $0.descriptor.properties.gestureKind == "geometry" }?.descriptor.properties
    }

    private func slot(of text: String) throws -> MockBackend.WidgetRecord {
        let view = try #require(backend.widgets.values.first { $0.descriptor.properties.text == text })
        return try #require(backend.widgets.values.first { $0.descriptor.properties.measuresIdealHeight == true && $0.children.contains(view.handle) })
    }

    private func y(of text: String) -> Double? {
        backend.widgets.values.first { $0.descriptor.properties.text == text }.map { $0.descriptor.properties.offsetY ?? 0 }
    }

    /// Answers one question of those that weren't answered yet, about a view with a square and 20 points around it.
    private func answerOne(_ known: inout [AskedSize: CGSize], from last: Bool, around: Double = 20) throws -> Bool {
        let slot = try slot(of: "Square")
        let open = (slot.descriptor.properties.askedSizes ?? []).filter { known[$0] == nil }
        guard let question = last ? open.last : open.first else { return false }
        let side = max(0, min(question.width ?? 1_000, question.height - around))
        known[question] = CGSize(width: question.width ?? side, height: side + around)
        backend.answer(slot.handle, question, with: known[question]!)
        reconciler.flushIfNeeded()
        return true
    }

    @Test("A layout can ask its views about sizes with a height, which the host answers one by one in any order", arguments: [false, true])
    func questions(lastFirst: Bool) throws {
        reconciler.mount(SquareOverRow { Counted(text: "Square"); Counted(text: "Row") })
        let natural = ["Square": 220.0]
        try layOut(offered: 150, heights: natural)
        // It isn't shown with its views placed by a guess.
        #expect(container?.opacity == 0)
        var known: [AskedSize: CGSize] = [:], rounds = 0
        while rounds < 10, try answerOne(&known, from: lastFirst) { rounds += 1 }
        #expect(rounds < 5 && known.keys.contains(AskedSize(width: 200, height: 0)))
        #expect(container?.opacity != 0)
        #expect(y(of: "Row") == 120)
        #expect(try slot(of: "Square").descriptor.properties.placedHeight == 120)

        // Other content around the square: only the places change.
        let before = evaluations
        known = [:]
        rounds = 0
        while rounds < 10, try answerOne(&known, from: lastFirst, around: 50) { rounds += 1 }
        #expect(rounds < 5 && y(of: "Row") == 120 && evaluations == before)
        // And in a high box the square is as wide as it can be.
        try layOut(offered: 500, heights: natural)
        while rounds < 20, try answerOne(&known, from: lastFirst, around: 50) { rounds += 1 }
        #expect(y(of: "Row") == 250 && evaluations == before)
    }

    @Test("What a view is offered at its own height, or without one, is no question")
    func noQuestions() throws {
        reconciler.mount(Column { Text("One"); Text("Two") })
        try layOut(offered: 500, heights: ["One": 90])
        #expect(backend.widgets.values.allSatisfy { $0.descriptor.properties.askedSizes == nil })
    }

    /// Plays the host, which offers a height, nil for no limit. Texts are 30 high.
    private func layOut(offered: Double?, width: Double = 200, rounds: Int = 6, heights: [String: Double] = [:]) throws {
        for _ in 0..<rounds {
            let views = backend.widgets.values.filter { $0.descriptor.properties.gestureKind == "geometry" }
            for view in views {
                let properties = view.descriptor.properties
                if properties.measuresIdealHeight == true {
                    let text = view.children.compactMap { backend.widgets[$0]?.descriptor.properties.text }.first ?? ""
                    backend.layOut(view.handle, size: CGSize(width: properties.frame?.width ?? 50, height: heights[text] ?? 30))
                } else {
                    backend.layOut(view.handle, size: CGSize(width: width, height: properties.layoutHeights == nil ? 999 : offered ?? 0))
                }
            }
            reconciler.flushIfNeeded()
        }
    }

    @Test("A layout is offered the height it has, not the window's, and its views the heights they are placed with")
    func offeredAndPlaced() throws {
        reconciler.mount(Changing())
        try layOut(offered: 250)
        #expect(container?.layoutHeights == LayoutHeights(least: 0, ideal: 70, most: .infinity, offered: 250, answer: 250))
        #expect(container?.frame?.maxHeight == .infinity && container?.frame?.height == nil)
        #expect(try slot(of: "Fill").descriptor.properties.placedHeight == 220)
        #expect(try slot(of: "Row").descriptor.properties.placedHeight == nil)
        #expect(y(of: "Row") == 220)

        // Another height places the views again, and evaluates none of them.
        let (before, views) = (evaluations, reconciler.evaluationCount)
        try layOut(offered: 400)
        #expect(try slot(of: "Fill").descriptor.properties.placedHeight == 370)
        #expect(y(of: "Row") == 370)
        #expect(evaluations == before && reconciler.evaluationCount == views)
        // With new views it does both.
        backend.tap(try #require(backend.findFirst(kind: .button)).handle)
        try layOut(offered: 300)
        #expect(y(of: "New row") == 270)
    }

    @Test("A layout with a greatest height doesn't fill, and tells its limits")
    func atMost() throws {
        reconciler.mount(AtMost { Text("Long") })
        for (offered, answer) in [(250.0, 90.0), (50, 50), (250, 90)] {
            try layOut(offered: offered, heights: ["Long": 90])
            #expect(container?.layoutHeights == LayoutHeights(least: 0, ideal: 90, most: 90, offered: offered, answer: answer))
            #expect(container?.frame?.maxHeight == nil && container?.frame?.height == nil)
            #expect(try slot(of: "Long").descriptor.properties.placedHeight == (answer == 90 ? nil : answer))
        }
    }

    @Test("Without a limit a layout is offered no height, and has its ideal one")
    func unlimited() throws {
        reconciler.mount(FillOverRow { Text("Fill"); Text("Row") })
        try layOut(offered: nil)
        #expect(container?.layoutHeights?.offered == nil && container?.layoutHeights?.answer == 70)
        #expect(try slot(of: "Fill").descriptor.properties.placedHeight == 40)
        #expect(y(of: "Row") == 40)
    }

    @Test("A layout that asks for widths only is as high as its content, and hears nothing of heights")
    func columnKeepsItsHeight() throws {
        reconciler.mount(Column { Counted(text: "One"); Counted(text: "Two") })
        try layOut(offered: 500)
        #expect(container?.layoutHeights == nil && container?.frame?.height == 60 && container?.frame?.maxHeight == nil)
        #expect(y(of: "Two") == 30)
        // A view that grows by itself isn't held at the height it was placed with, and the layout follows.
        #expect(try slot(of: "One").descriptor.properties.placedHeight == nil)
        try layOut(offered: 500, heights: ["One": 90])
        #expect(y(of: "Two") == 90 && container?.frame?.height == 120)
        #expect(try slot(of: "One").descriptor.properties.placedHeight == nil)
    }

    @Test("In a frame of a set height nothing has to be reported")
    func fixedFrame() throws {
        reconciler.mount(FillOverRow { Text("Fill"); Text("Row") }.frame(width: 200, height: 180))
        try layOut(offered: 999)
        #expect(container?.layoutHeights == nil && container?.frame?.height == 180)
        #expect(y(of: "Row") == 150)
    }

    @Test("Heights that go back and forth because of the layout's own answers come to rest at the lower one")
    func backAndForth() throws {
        reconciler.mount(FillOverRow { Text("Fill"); Text("Row") })
        try layOut(offered: 300)
        // What is around it gives it 200 when it takes 300, and 300 when it takes 200.
        var offers: [Double] = []
        for _ in 0..<20 {
            let answer = try #require(container?.layoutHeights?.answer)
            offers.append(answer)
            try layOut(offered: answer == 300 ? 200 : 300, rounds: 1)
        }
        #expect(offers.suffix(8).allSatisfy { $0 == 200 }, "\(offers)")
        // It still follows a new height.
        try layOut(offered: 350)
        #expect(container?.layoutHeights?.answer == 350)
    }

    @Test("A host that doesn't offer heights gets none of this")
    func otherHosts() throws {
        backend.offersHeightsToLayouts = false
        reconciler.mount(FillOverRow { Text("Fill"); Text("Row") })
        try layOut(offered: 250)
        #expect(container?.layoutHeights == nil && (container?.frame?.height ?? 0) > 400)
        #expect(backend.widgets.values.allSatisfy { $0.descriptor.properties.placedHeight == nil })
    }
}
