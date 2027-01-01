import Foundation
import TepCore

// The marks of a chart with two axes.

/// Where everything in a chart goes, for a size.
struct TepChartLayout {
    /// The part of a bar chart that a bar has for itself.
    struct Bar {
        var from: Double
        var to: Double
        var isHorizontal: Bool
        /// Side by side with others: which of how many.
        var slot = 0
        var slots = 1
    }

    /// The whole plot. When it scrolls, it is longer than the part that shows, and so is `width`.
    var plot: CGRect
    var viewport: CGRect
    var width: Double
    var chartHeight = 0.0
    var scrollsX = false
    var scrollsY = false
    var x: TepChartScale
    var y: TepChartScale
    var xAxis: TepChartAxisLayout
    var yAxis: TepChartAxisLayout
    /// What bars and areas reach from and to, by the index of their entry. They are stacked on each other.
    var bars: [Int: Bar] = [:]
    var areas: [Int: (from: Double, to: Double, isHorizontal: Bool)] = [:]

    init(entries: [_TepChartMarkEntry], configuration: _TepChartConfiguration, size: CGSize, legend: Double) {
        var xValues: [_TepChartAxisValue] = [], yValues: [_TepChartAxisValue] = []
        var xHasZero = false, yHasZero = false
        // The bars of one place: how far they reach up and down, and the groups that are side by side.
        var reach: [String: (up: Double, down: Double)] = [:], slots: [String] = []
        var totals: [String: Double] = [:]

        func key(_ entry: _TepChartMarkEntry, _ place: _TepChartAxisValue?) -> String {
            "\(entry.kind) \(place.map { "\($0)" } ?? "") \(entry.positionGroup ?? "")"
        }
        func isHorizontal(_ entry: _TepChartMarkEntry) -> Bool {
            if entry.xStart != nil { return true }
            if entry.yStart != nil { return false }
            // With one value there is only a length.
            if entry.x == nil || entry.y == nil { if case .numeric = entry.x { return true } else { return false } }
            if case .categorical = entry.y { return entry.x?.numericValue != nil }
            return (entry.yUnit != nil || entry.ySpan != nil) && entry.xUnit == nil && entry.xSpan == nil
        }
        func amount(_ entry: _TepChartMarkEntry) -> Double? { (isHorizontal(entry) ? entry.x : entry.y)?.numericValue }
        func place(_ entry: _TepChartMarkEntry) -> _TepChartAxisValue? { isHorizontal(entry) ? entry.y : entry.x }

        for entry in entries where entry.kind == .bar || entry.kind == .area {
            totals[key(entry, place(entry)), default: 0] += abs(amount(entry) ?? 0)
            if let group = entry.positionGroup, !slots.contains(group) { slots.append(group) }
        }
        let areaGroups = Set(entries.filter { $0.kind == .area }.map(\.group))

        for (index, entry) in entries.enumerated() {
            switch entry.kind {
            case .sector: continue
            case .bar, .area:
                let isHorizontal = isHorizontal(entry), key = key(entry, place(entry))
                let start = (isHorizontal ? entry.xStart : entry.yStart)?.numericValue
                let end = (isHorizontal ? entry.xEnd : entry.yEnd)?.numericValue ?? amount(entry)
                // A number that isn't one has no bar.
                guard let end, end.isFinite, start?.isFinite != false else { continue }
                var from = start ?? 0, to = end
                if start == nil, entry.stacking != .unstacked, entry.kind == .bar || areaGroups.count > 1 {
                    let total = totals[key] ?? 0
                    let part = entry.stacking == .normalized ? (total > 0 ? end / total : 0) : end
                    var place = reach[key] ?? (0, 0)
                    if entry.stacking == .center, reach[key] == nil { place = (-total / 2, -total / 2) }
                    if part >= 0 {
                        (from, to) = (place.up, place.up + part)
                        place.up = to
                    } else {
                        (from, to) = (place.down, place.down + part)
                        place.down = to
                    }
                    reach[key] = place
                }
                if entry.kind == .bar {
                    bars[index] = Bar(
                        from: from, to: to, isHorizontal: isHorizontal,
                        slot: entry.positionGroup.flatMap(slots.firstIndex) ?? 0, slots: entry.positionGroup == nil ? 1 : slots.count
                    )
                } else {
                    areas[index] = (from, to, isHorizontal)
                }
                if isHorizontal {
                    xValues += [.numeric(from), .numeric(to)]
                    xHasZero = xHasZero || start == nil
                } else {
                    yValues += [from, to].map { value in .numeric(entry.yLimit.map { min(max(value, $0.lowerBound), $0.upperBound) } ?? value) }
                    yHasZero = yHasZero || start == nil
                }
            default:
                break
            }
            // What the marks themselves say, except for the lengths of bars, which are above.
            let isLong = entry.kind == .bar || entry.kind == .area
            if !(isLong && isHorizontal(entry)) { xValues += Self.ends(of: entry.x, unit: entry.xUnit, span: entry.xSpan, isWide: entry.kind == .bar) }
            if !(isLong && !isHorizontal(entry)) { yValues += Self.ends(of: Self.limited(entry), unit: entry.yUnit, span: entry.ySpan, isWide: entry.kind == .bar) }
            if !isLong {
                xValues += [entry.xStart, entry.xEnd].compactMap { $0 }
                yValues += [entry.yStart, entry.yEnd].compactMap { $0 }
            }
        }

        let hasUpright = bars.values.contains { !$0.isHorizontal }, hasHorizontal = bars.values.contains(where: \.isHorizontal)
        x = TepChartScale(values: xValues, fixed: configuration.xDomain, order: configuration.xCategories, includesZero: xHasZero || configuration.xIncludesZero, rounds: hasHorizontal, type: configuration.xScale.type, edit: configuration.xScale.edit)
        y = TepChartScale(values: yValues, fixed: configuration.yDomain, order: configuration.yCategories, includesZero: yHasZero || configuration.yIncludesZero, rounds: !(hasHorizontal && !hasUpright), type: configuration.yScale.type, edit: configuration.yScale.edit)
        // Room for half of the first and the last bar, where they are at a number.
        if hasUpright, configuration.xDomain == nil, !x.isCategorical, !entries.contains(where: { $0.kind == .bar && ($0.xUnit != nil || $0.xSpan != nil) }) {
            x.widen(by: Self.gap(between: xValues) / 2)
        }
        if hasHorizontal, configuration.yDomain == nil, !y.isCategorical, !entries.contains(where: { $0.kind == .bar && ($0.yUnit != nil || $0.ySpan != nil) }) {
            y.widen(by: Self.gap(between: yValues) / 2)
        }

        let usual: @Sendable (TepChartTick) -> [_TepChartAxisPart] = { _ in
            [.gridLine(centered: nil, stroke: nil, color: nil), .label(_TepChartAxisLabel())]
        }
        // A line between categories says nothing.
        let xIsCategorical = x.isCategorical, yIsCategorical = y.isCategorical
        let label: @Sendable (TepChartTick) -> [_TepChartAxisPart] = { _ in [.label(_TepChartAxisLabel())] }
        let none = TepChartAxis([])
        // Marks with values on only one axis need no other.
        let hasX = entries.isEmpty || !xValues.isEmpty || configuration.xDomain != nil, hasY = entries.isEmpty || !yValues.isEmpty || configuration.yDomain != nil
        // The plot is this many times longer than the part that shows.
        func zoom(_ scale: TepChartScale, _ visible: Double?) -> Double { max(1, scale.length / max(visible ?? scale.length / 3, 1e-9)) }
        let zoomX = configuration.scrollsX ? zoom(x, configuration.xVisible) : 1
        let zoomY = configuration.scrollsY ? zoom(y, configuration.yVisible) : 1
        (scrollsX, scrollsY) = (configuration.scrollsX, configuration.scrollsY)
        xAxis = TepChartAxisLayout(
            configuration.showXAxis && hasX ? configuration.xAxis ?? TepChartAxis([_TepChartAxisMarks(parts: xIsCategorical ? label : usual)]) : none, scale: x, zoom: zoomX)
        yAxis = TepChartAxisLayout(
            configuration.showYAxis && hasY ? configuration.yAxis ?? TepChartAxis([_TepChartAxisMarks(parts: yIsCategorical ? label : usual)]) : none, scale: y, zoom: zoomY)

        let titleHeight = 16.0
        width = max(40, Double(size.width))
        let height = max(40, Double(size.height))
        chartHeight = height
        let left = max(12, yAxis.room(isOpposite: false, isVertical: true) + 4)
        let right = max(14, yAxis.room(isOpposite: true, isVertical: true) + 4)
        // What is written above the highest mark.
        let above = entries.compactMap { entry in
            entry.annotations.filter(\.takesRoomAbove).map { $0.height + $0.spacing }.max()
        }.max() ?? 0
        let top = max(10, above) + xAxis.room(isOpposite: true, isVertical: false)
            + (configuration.legendIsBelow ? 0 : legend) + (configuration.yAxisLabel == nil ? 0 : titleHeight)
        let bottom = max(6, xAxis.room(isOpposite: false, isVertical: false) + 4)
            + (configuration.legendIsBelow ? legend : 0) + (configuration.xAxisLabel == nil ? 0 : titleHeight)
        viewport = CGRect(x: left, y: top, width: max(16, width - left - right), height: max(16, height - top - bottom))
        plot = CGRect(x: left, y: top, width: viewport.width * zoomX, height: viewport.height * zoomY)
        width += plot.width - viewport.width
        if entries.contains(where: { $0.kind == .sector }) {
            plot = CGRect(x: 0, y: configuration.legendIsBelow ? 0 : legend, width: width, height: height - legend)
            viewport = plot
        }
        (x.start, x.end) = (plot.minX, plot.maxX)
        // Categories go down, as in a list. Numbers go up.
        (y.start, y.end) = y.isCategorical ? (plot.minY, plot.maxY) : (plot.maxY, plot.minY)
        Self.fit(&x, configuration.xScale)
        Self.fit(&y, configuration.yScale)
    }

    /// Turns an axis around, and leaves room at its ends.
    private static func fit(_ scale: inout TepChartScale, _ wanted: TepChartAxisScale) {
        if wanted.isReversed { swap(&scale.start, &scale.end) }
        let sign = scale.end < scale.start ? -1.0 : 1
        guard abs(scale.end - scale.start) > wanted.startPadding + wanted.endPadding else { return }
        scale.start += sign * wanted.startPadding
        scale.end -= sign * wanted.endPadding
    }

    private static func limited(_ entry: _TepChartMarkEntry) -> _TepChartAxisValue? {
        guard let limit = entry.yLimit, let y = entry.y?.numericValue else { return entry.y }
        return .numeric(min(max(y, limit.lowerBound), limit.upperBound))
    }

    /// A date with a unit is that whole day, month or so.
    static func interval(_ value: _TepChartAxisValue?, _ unit: Calendar.Component?) -> DateInterval? {
        guard case .date(let date) = value, let unit else { return nil }
        return Calendar.current.dateInterval(of: unit, for: date)
    }

    private static func ends(of value: _TepChartAxisValue?, unit: Calendar.Component?, span: ClosedRange<Double>?, isWide: Bool) -> [_TepChartAxisValue] {
        guard let value else { return [] }
        if let span, isWide {
            if case .date = value { return [span.lowerBound, span.upperBound].map { .date(Date(timeIntervalSince1970: $0)) } }
            return [.numeric(span.lowerBound), .numeric(span.upperBound)]
        }
        guard let interval = interval(value, unit) else { return [value] }
        let middle = interval.start.addingTimeInterval(interval.duration / 2)
        return isWide ? [.date(interval.start), .date(interval.end)] : [.date(middle)]
    }

    private static func gap(between values: [_TepChartAxisValue]) -> Double {
        let numbers = Set(values.compactMap(\.numericValue)).sorted()
        return zip(numbers, numbers.dropFirst()).map { $1 - $0 }.min() ?? 1
    }

    func place(_ value: _TepChartAxisValue?, _ unit: Calendar.Component?, on scale: TepChartScale) -> Double? {
        guard let value else { return nil }
        if let interval = Self.interval(value, unit), !scale.isCategorical {
            return scale.place(interval.start.timeIntervalSince1970 + interval.duration / 2)
        }
        return scale.place(value)
    }

    func point(_ entry: _TepChartMarkEntry) -> CGPoint? {
        // Without a value on one axis it is where the mark says in points, or in the middle.
        guard entry.x != nil || entry.y != nil else { return nil }
        let edges = entry.details.edges
        guard let x = entry.x == nil ? edges?.xStart.map({ plot.minX + $0 }) ?? plot.midX : place(entry.x, entry.xUnit, on: x),
              let y = entry.y == nil ? edges?.yStart.map({ plot.minY + $0 }) ?? plot.midY : place(entry.y, entry.yUnit, on: y) else { return nil }
        return CGPoint(x: x + entry.details.offset.xStart, y: y + entry.details.offset.yStart)
    }

    /// `width` of what `band` offers.
    private func thickness(_ width: _TepChartMarkEntry.Thickness, of band: Double) -> Double {
        switch width {
        case .automatic: max(1, band * 0.7)
        case .fixed(let width): width
        case .ratio(let ratio): max(1, band * ratio)
        case .inset(let inset): max(1, band - inset * 2)
        }
    }

    /// How much room there is for a mark at `value`.
    private func band(_ value: _TepChartAxisValue?, _ unit: Calendar.Component?, on scale: TepChartScale, gap: Double) -> Double {
        if scale.isCategorical { return scale.band }
        if let interval = Self.interval(value, unit) {
            return abs(scale.place(interval.end.timeIntervalSince1970) - scale.place(interval.start.timeIntervalSince1970))
        }
        return min(abs(scale.place(gap) - scale.place(0)), abs(scale.end - scale.start))
    }

    func rect(ofBar index: Int, _ entry: _TepChartMarkEntry, gap: Double) -> CGRect? {
        guard let bar = bars[index] else { return nil }
        let across = bar.isHorizontal ? y : x, along = bar.isHorizontal ? x : y
        let value = bar.isHorizontal ? entry.y : entry.x, unit = bar.isHorizontal ? entry.yUnit : entry.xUnit
        guard !along.isCategorical else { return nil }
        // Without a value on the other axis it is as thick as the plot.
        var side = bar.isHorizontal ? plot.minY : plot.minX, part = bar.isHorizontal ? plot.height : plot.width
        if value != nil {
            guard let middle = place(value, unit, on: across) else { return nil }
            var band = band(value, unit, on: across, gap: gap)
            let span = bar.isHorizontal ? entry.ySpan : entry.xSpan
            if let span { band = abs(across.place(span.upperBound) - across.place(span.lowerBound)) }
            // Each of several side by side has the middle of its part of the room.
            let room = entry.positionGroup == nil ? band : thickness(entry.details.span, of: band) / Double(bar.slots)
            // Bins that follow each other show no more than a line between them.
            part = span != nil && entry.thickness == .automatic ? max(1, room - 1) : thickness(entry.thickness, of: room)
            side = middle + room * (Double(bar.slot) - Double(bar.slots - 1) / 2) - part / 2
        }
        let one = along.place(bar.from), two = along.place(bar.to)
        let low = min(one, two), length = max(1, abs(two - one))
        var offset = entry.details.offset
        // A length that starts at zero has no ends of its own to move.
        if bar.isHorizontal, entry.xStart == nil { offset.keepLength(.horizontal) } else if !bar.isHorizontal, entry.yStart == nil { offset.keepLength(.vertical) }
        return offset.applied(to: withEdges(entry, bar.isHorizontal
            ? CGRect(x: low, y: side, width: length, height: part) : CGRect(x: side, y: low, width: part, height: length)))
    }

    func rect(ofRectangle entry: _TepChartMarkEntry) -> CGRect? {
        func span(_ value: _TepChartAxisValue?, _ unit: Calendar.Component?, _ from: _TepChartAxisValue?, _ to: _TepChartAxisValue?, _ scale: TepChartScale, _ size: _TepChartMarkEntry.Thickness) -> (Double, Double)? {
            if let from = from.flatMap(scale.place), let to = to.flatMap(scale.place) { return (min(from, to), max(1, abs(to - from))) }
            guard value != nil else { return (min(scale.start, scale.end), abs(scale.end - scale.start)) }
            guard let middle = place(value, unit, on: scale) else { return nil }
            let band = scale.isCategorical || unit != nil ? band(value, unit, on: scale, gap: 0) : 8
            let length = size == .automatic ? band : thickness(size, of: band)
            return (middle - length / 2, length)
        }
        guard let x = span(entry.x, entry.xUnit, entry.xStart, entry.xEnd, x, entry.thickness),
              let y = span(entry.y, entry.yUnit, entry.yStart, entry.yEnd, y, entry.height) else { return nil }
        return entry.details.offset.applied(to: withEdges(entry, CGRect(x: x.0, y: y.0, width: x.1, height: y.1)))
    }

    /// `rect` with the edges that the mark has in points.
    private func withEdges(_ entry: _TepChartMarkEntry, _ rect: CGRect) -> CGRect {
        guard let edges = entry.details.edges else { return rect }
        let left = edges.xStart.map { plot.minX + $0 } ?? rect.minX, right = edges.xEnd.map { plot.minX + $0 } ?? rect.maxX
        let top = edges.yStart.map { plot.minY + $0 } ?? rect.minY, bottom = edges.yEnd.map { plot.minY + $0 } ?? rect.maxY
        return CGRect(x: min(left, right), y: min(top, bottom), width: abs(right - left), height: abs(bottom - top))
    }

    /// The distance of the bars that are closest to each other, in values of the axis they stand on.
    func gap(_ entries: [_TepChartMarkEntry]) -> Double {
        Self.gap(between: entries.enumerated().compactMap { index, entry in bars[index].flatMap { $0.isHorizontal ? entry.y : entry.x } })
    }

    /// Points on the way through `points`.
    static func curve(_ points: [CGPoint], _ method: _TepChartInterpolationMethod) -> [CGPoint] {
        guard points.count > 1 else { return points }
        switch method.way {
        case .linear: return points
        case .stepStart: return [points[0]] + zip(points, points.dropFirst()).flatMap { [CGPoint(x: $0.x, y: $1.y), $1] }
        case .stepEnd: return [points[0]] + zip(points, points.dropFirst()).flatMap { [CGPoint(x: $1.x, y: $0.y), $1] }
        case .stepCenter:
            return [points[0]] + zip(points, points.dropFirst()).flatMap { one, two -> [CGPoint] in
                let middle = (one.x + two.x) / 2
                return [CGPoint(x: middle, y: one.y), CGPoint(x: middle, y: two.y), two]
            }
        case .monotone, .catmullRom, .cardinal:
            guard points.count > 2 else { return points }
            let steps = points.count > 200 ? 4 : 12
            var out = [points[0]]
            let tangents = method == .monotone ? monotone(points) : []
            for index in 0..<(points.count - 1) {
                let one = points[index], two = points[index + 1]
                let start: CGPoint, end: CGPoint
                if method == .monotone {
                    let width = two.x - one.x
                    start = CGPoint(x: width, y: tangents[index] * width)
                    end = CGPoint(x: width, y: tangents[index + 1] * width)
                } else {
                    let before = points[max(0, index - 1)], after = points[min(points.count - 1, index + 2)]
                    start = tangent(before, one, two, method.way)
                    let back = tangent(after, two, one, method.way)
                    end = CGPoint(x: -back.x, y: -back.y)
                }
                for step in 1...steps {
                    let t = Double(step) / Double(steps), t2 = t * t, t3 = t2 * t
                    let a = 2 * t3 - 3 * t2 + 1, b = t3 - 2 * t2 + t, c = 3 * t2 - 2 * t3, d = t3 - t2
                    out.append(CGPoint(x: a * one.x + b * start.x + c * two.x + d * end.x, y: a * one.y + b * start.y + c * two.y + d * end.y))
                }
            }
            return out
        }
    }

    /// The direction at `one` on the way to `two`, coming from `before`.
    private static func tangent(_ before: CGPoint, _ one: CGPoint, _ two: CGPoint, _ way: _TepChartInterpolationMethod.Way) -> CGPoint {
        var alpha = 0.0, strength = 1.0
        if case .catmullRom(let given) = way { alpha = given }
        if case .cardinal(let tension) = way { strength = 1 - tension }
        // Points far from each other count for less, by the power of `alpha`.
        let last = pow(hypot(one.x - before.x, one.y - before.y), alpha), next = pow(hypot(two.x - one.x, two.y - one.y), alpha)
        guard alpha > 0, last > 0, next > 0 else { return CGPoint(x: (two.x - before.x) / 2 * strength, y: (two.y - before.y) / 2 * strength) }
        func along(_ before: Double, _ one: Double, _ two: Double) -> Double {
            (one - before) * next / last - (two - before) * next / (last + next) + (two - one)
        }
        return CGPoint(x: along(before.x, one.x, two.x), y: along(before.y, one.y, two.y))
    }

    /// The slopes at the points, such that the curve never goes beyond them (Fritsch and Carlson).
    private static func monotone(_ points: [CGPoint]) -> [Double] {
        let slopes = zip(points, points.dropFirst()).map { one, two in two.x == one.x ? 0 : Double((two.y - one.y) / (two.x - one.x)) }
        var tangents = [slopes[0]]
        for (one, two) in zip(slopes, slopes.dropFirst()) {
            tangents.append(one * two <= 0 ? 0 : 2 * one * two / (one + two))
        }
        return tangents + [slopes[slopes.count - 1]]
    }
}

extension TepChartScale {
    mutating func widen(by amount: Double) { domain = (domain.lowerBound - amount)...(domain.upperBound + amount) }
}

extension _TepChartMarkEntry {
    var group: String { part ?? series ?? foregroundGroup ?? "" }
}

extension TepChartRenderer {
    @MainActor
    static func drawPlot(
        _ layout: TepChartLayout, entries: [_TepChartMarkEntry], configuration: _TepChartConfiguration, part: TepChartPart = .whole,
        color colorFor: (_TepChartMarkEntry, Int) -> TepCore.Color, into context: inout TepCore.GraphicsContext
    ) {
        let plot = layout.plot, window = part.window
        if case .fixed = part {
            // An axis stays when only the other one scrolls.
            if !layout.scrollsY { layout.yAxis.draw(scale: layout.y, plot: layout.viewport, isVertical: true, hasLines: false, into: &context) }
            if !layout.scrollsX { layout.xAxis.draw(scale: layout.x, plot: layout.viewport, isVertical: false, hasLines: false, into: &context) }
            drawTitles(layout, configuration, into: &context)
            return
        }
        let isWhole = window == nil
        layout.yAxis.draw(scale: layout.y, plot: plot, isVertical: true, hasLabels: isWhole || layout.scrollsY, window: window, into: &context)
        layout.xAxis.draw(scale: layout.x, plot: plot, isVertical: false, hasLabels: isWhole || layout.scrollsX, window: window, into: &context)
        /// Whether something shows in the part that is drawn.
        func isSeen(_ frame: CGRect) -> Bool {
            guard let window else { return true }
            return window.insetBy(dx: -4, dy: -4).intersects(CGRect(x: frame.minX, y: frame.minY, width: max(frame.width, 1), height: max(frame.height, 1)))
        }
        /// Draws a mark, or with `stroke` the line of one, in the mark's style and with its effects.
        func paint(_ path: TepCore.Path, _ entry: _TepChartMarkEntry, _ color: TepCore.Color, stroke: TepCore.StrokeStyle? = nil) {
            var context = entry.details.applied(to: context, path)
            // Functions go on beyond the axes.
            if entry.isSampled { context.clip(to: plot.insetBy(dx: -1, dy: -1)) }
            var shading = TepCore.GraphicsContext.Shading.color(color)
            if let paint = entry.details.paint {
                context.opacity *= entry.opacity
                shading = paint.shading
                if entry.details.alignsWithPlot {
                    context.clip(to: stroke.map { path.strokedPath($0) } ?? path)
                    context.fill(TepCore.Path(plot), with: shading)
                    return
                }
            }
            if let stroke { context.stroke(path, with: shading, style: stroke) } else { context.fill(path, with: shading) }
        }
        /// The part of a line from left to right that shows.
        func seen(_ points: [CGPoint]) -> [CGPoint] {
            guard let window, points.count > 2 else { return points }
            let first = points.lastIndex { $0.x < window.minX - 8 } ?? 0
            let last = points[first...].firstIndex { $0.x > window.maxX + 8 } ?? points.count - 1
            return Array(points[first...last])
        }

        func note(_ entry: _TepChartMarkEntry, _ index: Int, _ frame: CGRect) {
            // Its text can be far longer than the mark.
            guard !entry.annotations.isEmpty, isSeen(frame.insetBy(dx: -300, dy: -100)) else { return }
            for (number, annotation) in entry.annotations.enumerated() {
                draw(annotation, tag: TepChartView.tag(ofMark: index, annotation: number), around: frame, layout, into: &context)
            }
        }
        /// The mark's own view, or a shape.
        func drawSymbol(_ entry: _TepChartMarkEntry, _ index: Int, at point: CGPoint, _ color: TepCore.Color) {
            guard isSeen(CGRect(x: point.x, y: point.y, width: 0, height: 0).insetBy(dx: -max(entry.symbolSize, 50), dy: -max(entry.symbolSize, 50))) else { return }
            if entry.details.symbol != nil, let picture = context.resolveSymbol(id: TepChartView.tag(ofMark: index)) {
                entry.details.applied(to: context).draw(picture, at: point)
            } else {
                paint((entry.symbol ?? TepChartShape("circle")).path(at: point, size: entry.symbolSize), entry, color)
            }
        }

        typealias Mark = (offset: Int, element: _TepChartMarkEntry)
        /// The marks that are one line or area.
        var groups: [String: [Mark]] = [:]
        func name(_ entry: _TepChartMarkEntry) -> String { "\(entry.kind) \(entry.group)" }
        // Each mark is over those before it. A line or an area is where its first mark is.
        var marks: [Mark] = []
        for (index, entry) in entries.enumerated() {
            if entry.kind == .line || entry.kind == .area {
                groups[name(entry), default: []].append((index, entry))
                if groups[name(entry)]!.count > 1 { continue }
            }
            marks.append((index, entry))
        }
        marks.sort { ($0.element.details.zIndex, $0.offset) < ($1.element.details.zIndex, $1.offset) }
        func group(_ entry: _TepChartMarkEntry) -> [Mark] {
            let marks = groups[name(entry)] ?? []
            return entry.keepsOrder ? marks : marks.sorted { ($0.element.x?.numericValue ?? 0, $0.offset) < ($1.element.x?.numericValue ?? 0, $1.offset) }
        }

        let gap = layout.gap(entries)
        for (index, entry) in marks {
            switch entry.kind {
            case .area:
                let isHorizontal = layout.areas[index]?.isHorizontal == true
                let group = isHorizontal ? groups[name(entry)]!.sorted { ($0.element.y?.numericValue ?? 0, $0.offset) < ($1.element.y?.numericValue ?? 0, $1.offset) } : group(entry)
                /// Across the axis that the area lies along.
                let points: [(place: Double, from: Double, to: Double)] = group.compactMap { index, entry in
                    let along = isHorizontal ? layout.y : layout.x, across = isHorizontal ? layout.x : layout.y
                    guard let place = isHorizontal ? layout.place(entry.y, entry.yUnit, on: along) : layout.place(entry.x, entry.xUnit, on: along),
                          let area = layout.areas[index], !across.isCategorical else { return nil }
                    var offset = entry.details.offset
                    if isHorizontal {
                        if entry.xStart == nil { offset.keepLength(.horizontal) }
                        let x = offset.horizontal(across.place(area.from), across.place(area.to))
                        return (place + offset.yStart, x.0, x.1)
                    }
                    if entry.yStart == nil { offset.keepLength(.vertical) }
                    let y = offset.vertical(across.place(area.from), across.place(area.to))
                    return (place + offset.xStart, y.0, y.1)
                }
                func edge(_ end: (_ point: (place: Double, from: Double, to: Double)) -> Double) -> [CGPoint] {
                    let curve = TepChartLayout.curve(points.map { CGPoint(x: $0.place, y: end($0)) }, entry.interpolation)
                    return isHorizontal ? curve.map { CGPoint(x: $0.y, y: $0.x) } : seen(curve)
                }
                guard points.count > 1, let first = group.first else { continue }
                var path = TepCore.Path()
                path.addLines(edge { $0.to })
                for point in edge({ $0.from }).reversed() { path.addLine(to: point) }
                path.closeSubpath()
                // Areas on each other are solid. One alone lets the lines of the axes through.
                let isStacked = first.element.yStart == nil && first.element.xStart == nil && first.element.color == nil && first.element.foregroundGroup != nil
                paint(path, first.element, colorFor(first.element, first.offset).opacity(first.element.opacity * (isStacked ? 0.8 : first.element.color == nil ? 0.4 : 1)))
                if let top = points.min(by: { $0.to < $1.to }) { note(first.element, first.offset, CGRect(x: isHorizontal ? top.to : top.place, y: isHorizontal ? top.place : top.to, width: 0, height: 0)) }

            case .rectangle, .bar:
                let isBar = entry.kind == .bar
                guard let whole = isBar ? layout.rect(ofBar: index, entry, gap: gap) : layout.rect(ofRectangle: entry) else { continue }
                let rect = isBar ? whole.intersection(plot) : whole
                guard !rect.isNull else { continue }
                if isSeen(rect) {
                    let radius = min(isBar || entry.hasCornerRadius ? entry.cornerRadius : 0, min(rect.width, rect.height) / 2)
                    let path = radius > 0 ? TepCore.Path(roundedRect: rect, cornerRadius: radius) : TepCore.Path(rect)
                    paint(path, entry, colorFor(entry, index).opacity(entry.opacity))
                }
                note(entry, index, rect)

            case .line:
                let group = group(entry)
                let points = group.compactMap { index, entry in layout.point(entry).map { (index, entry, $0) } }
                guard let first = group.first, !points.isEmpty else { continue }
                let color = colorFor(first.element, first.offset).opacity(first.element.opacity)
                if points.count > 1 {
                    var path = TepCore.Path()
                    let line = TepChartLayout.curve(points.map(\.2), first.element.interpolation)
                    // Dashes are counted from the start of the line.
                    path.addLines(first.element.stroke.dash.isEmpty && !first.element.keepsOrder ? seen(line) : line)
                    paint(path, first.element, color, stroke: first.element.stroke)
                }
                for (index, entry, point) in points {
                    if entry.symbol != nil || entry.details.symbol != nil || points.count == 1 { drawSymbol(entry, index, at: point, color) }
                    note(entry, index, CGRect(x: point.x, y: point.y, width: 0, height: 0))
                }

            case .point:
                guard let point = layout.point(entry) else { continue }
                let size = entry.symbolSize
                drawSymbol(entry, index, at: point, colorFor(entry, index).opacity(entry.opacity))
                note(entry, index, CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size))

            case .rule:
                let from, to: CGPoint
                let offset = entry.details.offset, edges = entry.details.edges
                func end(_ value: _TepChartAxisValue?, _ scale: TepChartScale, _ points: Double?, from start: Double, or edge: Double) -> Double {
                    value.flatMap(scale.place) ?? points.map { start + $0 } ?? edge
                }
                if let y = layout.place(entry.y, entry.yUnit, on: layout.y) {
                    let x = offset.horizontal(
                        end(entry.xStart, layout.x, edges?.xStart, from: plot.minX, or: plot.minX), end(entry.xEnd, layout.x, edges?.xEnd, from: plot.minX, or: plot.maxX))
                    (from, to) = (CGPoint(x: x.0, y: y + offset.yStart), CGPoint(x: x.1, y: y + offset.yStart))
                } else if let x = layout.place(entry.x, entry.xUnit, on: layout.x) {
                    let y = offset.vertical(
                        // Values go up from the start, points down.
                        end(entry.yStart, layout.y, edges?.yStart, from: plot.minY, or: entry.yEnd == nil ? plot.minY : plot.maxY),
                        end(entry.yEnd, layout.y, edges?.yEnd, from: plot.minY, or: entry.yStart == nil ? plot.maxY : plot.minY))
                    (from, to) = (CGPoint(x: x + offset.xStart, y: y.0), CGPoint(x: x + offset.xStart, y: y.1))
                } else {
                    continue
                }
                var path = TepCore.Path()
                path.move(to: from)
                path.addLine(to: to)
                let color = (entry.color ?? entry.foregroundGroup.map { _ in colorFor(entry, 0) } ?? TepCore.Color.secondary).opacity(entry.opacity)
                var stroke = entry.stroke
                if !entry.hasLineStyle { stroke.lineWidth = 1 }
                paint(path, entry, color, stroke: stroke)
                let frame = CGRect(x: min(from.x, to.x), y: min(from.y, to.y), width: abs(to.x - from.x), height: abs(to.y - from.y))
                note(entry, index, frame)
                if let text = entry.annotationText {
                    TepChartAxisLayout.draw([_DrawnText(text, color: color)], at: CGPoint(x: frame.minX + 6, y: max(14, frame.minY - 2)), anchor: .bottomLeading, into: &context)
                }

            case .sector:
                // A chart of sectors has no plot.
                break
            }
        }
        if isWhole { drawTitles(layout, configuration, into: &context) }
    }

    @MainActor
    private static func drawTitles(_ layout: TepChartLayout, _ configuration: _TepChartConfiguration, into context: inout TepCore.GraphicsContext) {
        let plot = layout.viewport
        if let title = configuration.yAxisLabel {
            TepChartAxisLayout.draw([_DrawnText(title, color: .secondary)], at: CGPoint(x: 4, y: plot.minY - 6), anchor: .bottomLeading, into: &context)
        }
        if let title = configuration.xAxisLabel {
            let y = plot.maxY + layout.xAxis.room(isOpposite: false, isVertical: false) + 6
            TepChartAxisLayout.draw([_DrawnText(title, color: .secondary)], at: CGPoint(x: plot.midX, y: y), anchor: .top, into: &context)
        }
    }

    @MainActor
    static func draw(
        _ annotation: TepChartAnnotation, tag: String, at point: CGPoint, anchor: TepCore.UnitPoint, into context: inout TepCore.GraphicsContext
    ) {
        if annotation.view != nil, let picture = context.resolveSymbol(id: tag) {
            context.draw(picture, at: point, anchor: anchor)
        } else {
            TepChartAxisLayout.draw(annotation.lines, at: point, anchor: anchor, into: &context)
        }
    }

    @MainActor
    static func draw(
        _ annotation: TepChartAnnotation, tag: String, around frame: CGRect, _ layout: TepChartLayout, into context: inout TepCore.GraphicsContext
    ) {
        let gap = annotation.spacing
        var (point, anchor): (CGPoint, TepCore.UnitPoint) = switch annotation.place {
        case .above: (CGPoint(x: frame.midX, y: frame.minY - gap), .bottom)
        case .below: (CGPoint(x: frame.midX, y: frame.maxY + gap), .top)
        case .leading: (CGPoint(x: frame.minX - gap, y: frame.midY), .trailing)
        case .trailing: (CGPoint(x: frame.maxX + gap, y: frame.midY), .leading)
        case .center: (CGPoint(x: frame.midX, y: frame.midY), .center)
        }
        // At the leading or trailing end of a long mark.
        if annotation.place == .above || annotation.place == .below, annotation.alignment != 0.5 {
            point.x = frame.minX + frame.width * annotation.alignment
            anchor = TepCore.UnitPoint(x: annotation.alignment, y: anchor.y)
        }
        var size = TepChartAxisLayout.size(annotation.lines)
        if annotation.view != nil, let own = context.resolveSymbol(id: tag)?.size { size = (own.width, own.height) }
        let plot = layout.plot
        point.x = TepChartAnnotation.fitted(
            point.x, length: size.width, anchor: anchor.x, annotation.limitsX, chart: 0...layout.width, plot: plot.minX...plot.maxX)
        point.y = TepChartAnnotation.fitted(
            point.y, length: size.height, anchor: anchor.y, annotation.limitsY, chart: 0...layout.chartHeight, plot: plot.minY...plot.maxY)
        draw(annotation, tag: tag, at: point, anchor: anchor, into: &context)
    }
}
