import TepCore

/// The heights, spacing included, that a lazily built list's rows had when they were last built,
/// and estimates for the others: a placeholder is as tall as the rows it stands in for.
/// (`TepWinUI.Core/LazyRows.cs` is the same for Windows.)
struct LazyRowHeights {
    private static let minimumEstimate = 4.0

    /// The width the rows were laid out at.
    let width: Double
    private var known: [Double] // 0: not built yet
    private var estimates: [Double]

    init(total: Int, width: Double, estimate: Double) {
        self.width = width
        known = Array(repeating: 0, count: total)
        estimates = Array(repeating: max(estimate, Self.minimumEstimate), count: total)
    }

    /// How many rows there are. When rows come or go, the others keep their heights.
    var total: Int {
        get { known.count }
        set {
            let added = max(0, newValue - known.count)
            let estimate = estimates.last ?? Self.minimumEstimate
            known = known.prefix(newValue) + Array(repeating: 0, count: added)
            estimates = estimates.prefix(newValue) + Array(repeating: estimate, count: added)
        }
    }

    /// A row's height. Setting it records what it was when built.
    subscript(row: Int) -> Double {
        get { known[row] > 0 ? known[row] : estimates[row] }
        set { if known.indices.contains(row) { known[row] = newValue } }
    }

    func sum(_ rows: Range<Int>) -> Double {
        rows.clamped(to: 0..<total).reduce(0) { $0 + self[$1] }
    }

    /// Changes the estimates of the first `count` rows so that they add up to `height`; returns how
    /// much of it they cannot take up.
    mutating func fitLeading(_ count: Int, to height: Double) -> Double {
        let built = known.prefix(count).filter { $0 > 0 }
        let rest = height - built.reduce(0, +)
        let unknown = min(count, total) - built.count
        guard unknown > 0 else { return rest }
        let each = max(Self.minimumEstimate, rest / Double(unknown))
        for row in 0..<min(count, total) { estimates[row] = each }
        return rest - each * Double(unknown)
    }

    /// The row `distance` below the top of row `from`, with a fraction for how far into it.
    func row(at distance: Double, from: Int) -> Double {
        var rest = distance
        for row in from..<max(from, total) {
            if rest < self[row] { return Double(row) + max(0, rest) / self[row] }
            rest -= self[row]
        }
        return Double(total)
    }
}

/// Where a lazily built list's rows are, top to bottom, in the widget that holds them.
struct LazyRowsGeometry {
    /// Where the rows before the built ones start.
    var hiddenTop: Double
    var builtTop: Double
    /// Where the rows after the built ones start.
    var builtBottom: Double
    var heights: LazyRowHeights

    private func row(at y: Double, _ span: LazyRowsSpan) -> Double {
        if y < builtTop { return heights.row(at: y - hiddenTop, from: 0) }
        if y >= builtBottom || builtBottom <= builtTop {
            return heights.row(at: y - builtBottom, from: span.builtFirst + span.builtCount)
        }
        return Double(span.builtFirst) + (y - builtTop) / (builtBottom - builtTop) * Double(span.builtCount)
    }

    func visibleRows(in viewport: Range<Double>, _ span: LazyRowsSpan) -> Range<Int>? {
        guard !viewport.isEmpty, span.total > 0 else { return nil }
        let first = max(0, min(Int(row(at: viewport.lowerBound, span)), span.total - 1))
        return first..<min(max(Int(row(at: viewport.upperBound, span).rounded(.up)), first + 1), span.total)
    }

    /// The rows to build for a viewport, or nil while the built ones reach half a page beyond it
    /// either way. A page and a half is built each way, so a list asks again only after scrolling
    /// about a page. Rows built for an estimate that was far too low, as after a long jump, go again.
    /// While `isFilling`, only some of them are there yet, and the built ones have to reach all the way.
    func neededRows(in viewport: Range<Double>, _ span: LazyRowsSpan, isFilling: Bool = false) -> Range<Int>? {
        guard let visible = visibleRows(in: viewport, span) else { return nil }
        let first = visible.lowerBound, end = visible.upperBound
        let page = end - first
        let margin = max(page * 3 / 2, 10), reserve = isFilling ? margin : page / 2
        let isEnough = span.builtFirst <= max(0, first - reserve)
            && span.builtFirst + span.builtCount >= min(span.total, end + reserve)
        guard !isEnough || span.builtCount > 2 * (page + 2 * margin) else { return nil }
        return max(0, first - margin)..<min(span.total, end + margin)
    }

    /// The rows to build next on the way to `needed`: at first those in view, and then a few more with each layout, since
    /// building many at once would stop the scrolling for a moment.
    func nextRows(to needed: Range<Int>, in viewport: Range<Double>, _ span: LazyRowsSpan, step: Int = 2) -> Range<Int> {
        guard let visible = visibleRows(in: viewport, span) else { return needed }
        let built = span.builtFirst..<(span.builtFirst + span.builtCount)
        // What is built stays, unless rows between it and the view would have to be built as well.
        let isNear = built.lowerBound <= visible.upperBound + step && visible.lowerBound - step <= built.upperBound
        let start = isNear ? min(built.lowerBound, visible.lowerBound)..<max(built.upperBound, visible.upperBound) : visible
        return max(needed.lowerBound, start.lowerBound - step)..<min(needed.upperBound, start.upperBound + step)
    }
}
