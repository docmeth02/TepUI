import Foundation
import TepCore

// Where the values of an axis are, and what is drawn at them.

/// Which values of an axis have marks.
package enum TepChartAxisValues: Equatable, Sendable {
    case automatic(count: Int?, minimumStride: Double = 0)
    case stride(Double)
    case dates(Calendar.Component, count: Int)
    case explicit([_TepChartAxisValue])
}

/// A value of an axis that has a mark.
package struct TepChartTick: Equatable, Sendable {
    package var value: _TepChartAxisValue
    package var index: Int
    package var count: Int
}

/// What is drawn at a value of an axis.
public indirect enum _TepChartAxisPart: Sendable {
    case gridLine(centered: Bool?, stroke: TepCore.StrokeStyle?, color: TepCore.Color?)
    case tick(centered: Bool?, length: _TepChartTickLength, stroke: TepCore.StrokeStyle?, color: TepCore.Color?)
    case label(_TepChartAxisLabel)
    case moved(_TepChartAxisPart, by: CGSize)

    /// Without the ways it is moved, and all of them together.
    var plain: (part: _TepChartAxisPart, offset: CGSize) {
        guard case .moved(let part, let offset) = self else { return (self, .zero) }
        let inner = part.plain
        return (inner.part, CGSize(width: inner.offset.width + offset.width, height: inner.offset.height + offset.height))
    }
}

public enum _TepChartTickLength: Sendable {
    case points(Double)
    /// To the end of its label or of the longest one, and further.
    case label(past: Double)
    case longestLabel(past: Double)

    /// What is between the plot and the labels.
    var besideLabel: Double { if case .points(let points) = self { points } else { 0 } }
    func reach(label: Double, longest: Double) -> Double {
        switch self {
        case .points(let points): points
        case .label(let past): label + past
        case .longestLabel(let past): longest + past
        }
    }
}

public struct _TepChartAxisLabel: Sendable {
    /// The lines that the app gave, or nil for the value in the usual form.
    package var lines: [_DrawnText]?
    /// Writes a value in the format that the app gave.
    var format: (@Sendable (_TepChartAxisValue) -> String?)?
    var isCentered: Bool?
    var spacing: Double?
    var allowsOverlap = false
    var minimumSpacing = 0.0
    /// Which part of the label is at the value.
    var anchor: TepCore.UnitPoint?
    /// 1 reads downwards, -1 upwards.
    var quarterTurns = 0
    var color: TepCore.Color?
    var size: Double?

    nonisolated package init() {}
}

/// One `AxisMarks`.
public struct _TepChartAxisMarks: Sendable {
    /// At the top or the trailing side, not at the bottom or the leading side.
    package var isOpposite: Bool
    package var values: TepChartAxisValues
    package var parts: @Sendable (TepChartTick) -> [_TepChartAxisPart]

    nonisolated package init(
        isOpposite: Bool = false, values: TepChartAxisValues = .automatic(count: nil),
        parts: @escaping @Sendable (TepChartTick) -> [_TepChartAxisPart]
    ) {
        self.isOpposite = isOpposite
        self.values = values
        self.parts = parts
    }
}

/// The marks that an app gave an axis. They hold closures, so two are only equal when both are empty.
package struct TepChartAxis: Equatable, Sendable {
    package var marks: [_TepChartAxisMarks]

    nonisolated package init(_ marks: [_TepChartAxisMarks]) { self.marks = marks }

    nonisolated public static func == (one: TepChartAxis, other: TepChartAxis) -> Bool {
        one.marks.isEmpty && other.marks.isEmpty
    }
}

/// Text or a view next to a mark.
struct TepChartAnnotation: Equatable, Sendable {
    enum Place: Sendable { case above, below, leading, trailing, center }
    var lines: [_DrawnText]
    /// If it is more than text.
    var view: TepChartView?
    var place: Place
    var spacing: Double
    /// 0 for the leading end of the mark, 1 for the trailing end.
    var alignment = 0.5

    /// What it stays in.
    enum Limits: Equatable, Sendable { case none, plot, chart }

    var limitsX = Limits.chart
    var limitsY = Limits.chart
    /// Whether the plot gets lower so that it has room above the highest mark.
    var makesRoom = true

    /// Where it goes along one axis, for a place that is `anchor` of its length from its start.
    static func fitted(_ place: Double, length: Double, anchor: Double, _ limits: Limits, chart: ClosedRange<Double>, plot: ClosedRange<Double>) -> Double {
        if limits == .none { return place }
        let room = limits == .plot ? plot : chart
        // What is longer than the room begins where that does.
        return max(min(place, room.upperBound - length * (1 - anchor)), room.lowerBound + length * anchor)
    }

    var takesRoomAbove: Bool { place == .above && makesRoom }

    /// About how high it is, before it is drawn.
    var height: Double { view == nil ? TepChartAxisLayout.size(lines).height : max(TepChartAxisLayout.size(lines).height + 8, 24) }
}

/// Turns the values of an axis into places from `start` to `end`.
struct TepChartScale {
    var categories: [String] = []
    var isDate = false
    var domain: ClosedRange<Double> = 0...1
    var start = 0.0
    var end = 1.0
    var type = ScaleType.linear

    /// `rounds` widens the domain to round numbers, unless `fixed` is given.
    init(values: [_TepChartAxisValue], fixed: ClosedRange<Double>?, order: [String]?, includesZero: Bool, rounds: Bool, type: ScaleType = .linear, edit: TepChartDomainEdit? = nil) {
        self.type = type
        let isLog = type == .log
        var numbers: [Double] = []
        for value in values {
            switch value {
            case .categorical(let name): if !categories.contains(name) { categories.append(name) }
            case .date(let date): isDate = true; numbers.append(date.timeIntervalSince1970)
            case .numeric(let number): if number.isFinite, !isLog || number > 0 { numbers.append(number) }
            }
        }
        if let order { categories = order + categories.filter { !order.contains($0) } }
        if includesZero, !isDate, !isLog { numbers.append(0) }
        if let edit {
            if !categories.isEmpty {
                categories = edit.values(categories.map { .categorical($0) }).map(\.labelText)
            } else if let low = numbers.min(), let high = numbers.max() {
                numbers = edit.values([low, high].map { isDate ? .date(Date(timeIntervalSince1970: $0)) : .numeric($0) }).compactMap(\.numericValue)
            }
        }
        var low = fixed?.lowerBound ?? numbers.min() ?? 0, high = fixed?.upperBound ?? numbers.max() ?? 1
        if isLog {
            if high <= 0 { high = 1 }
            if low <= 0 { low = min(1, high / 10) }
            if fixed == nil {
                (low, high) = (pow(10, log10(low).rounded(.down)), pow(10, log10(high).rounded(.up)))
                if high <= low { high = low * 10 }
            }
        }
        if high <= low { high = low + 1 }
        if rounds, fixed == nil, !isDate, !isLog {
            let step = Self.step(from: low, to: high, count: 5)
            low = (low / step).rounded(.down) * step
            high = (high / step).rounded(.up) * step
        }
        domain = low...high
    }

    var isCategorical: Bool { !categories.isEmpty }
    /// What a category has for itself.
    var band: Double { abs(end - start) / Double(max(1, categories.count)) }

    func place(_ number: Double) -> Double {
        // Nothing is so small that a logarithm would have a place for zero.
        let number = type == .log ? max(number, domain.lowerBound / 1000) : number
        let low = type.bent(domain.lowerBound), high = type.bent(domain.upperBound)
        return start + (type.bent(number) - low) / (high - low) * (end - start)
    }

    func place(_ value: _TepChartAxisValue) -> Double? {
        if let number = value.numericValue { return isCategorical || !number.isFinite ? nil : place(number) }
        guard case .categorical(let name) = value, let index = categories.firstIndex(of: name) else { return nil }
        return start + (Double(index) + 0.5) / Double(categories.count) * (end - start)
    }

    /// The opposite of `place`. Numbers go on beyond the ends, categories don't.
    func value(at place: Double) -> _TepChartAxisValue? {
        let part = (place - start) / (end - start)
        guard part.isFinite, !isCategorical || (part >= 0 && part <= 1) else { return nil }
        if isCategorical { return .categorical(categories[min(Int(part * Double(categories.count)), categories.count - 1)]) }
        let low = type.bent(domain.lowerBound), high = type.bent(domain.upperBound)
        let number = type == .linear ? domain.lowerBound + part * (domain.upperBound - domain.lowerBound) : type.straight(low + part * (high - low))
        return isDate ? .date(Date(timeIntervalSince1970: number)) : .numeric(number)
    }

    /// The value at the leading end of the visible part when the plot is scrolled to `place`.
    func leading(at place: Double) -> _TepChartAxisValue? {
        value(at: isCategorical ? min(max(place, min(start, end)), max(start, end) - 0.01) + band / 2 : place)
    }

    /// Where the plot has to be scrolled to for `value` to be at the leading end.
    func leadingPlace(of value: _TepChartAxisValue) -> Double? { place(value).map { isCategorical ? $0 - band / 2 : $0 } }

    /// In values, or in categories.
    var length: Double { isCategorical ? Double(categories.count) : domain.upperBound - domain.lowerBound }

    /// 1, 2 or 5 times a power of ten that divides the range in about `count` parts.
    static func step(from low: Double, to high: Double, count: Int, minimum: Double = 0) -> Double {
        let raw = max((high - low) / Double(max(1, count)), minimum)
        guard raw > 0, raw.isFinite else { return 1 }
        let power = pow(10, log10(raw).rounded(.down))
        return [1.0, 2, 5, 10].map { $0 * power }.filter { $0 >= minimum * 0.999_999 }.min { abs(log($0 / raw)) < abs(log($1 / raw)) } ?? raw
    }

    /// The values with a mark, and the part of a date in which they differ.
    /// `zoom` is how many times longer than the visible part the axis is.
    func ticks(_ values: TepChartAxisValues, zoom: Double = 1, calendar: Calendar = .current) -> (values: [_TepChartAxisValue], unit: Calendar.Component?) {
        let low = domain.lowerBound, high = domain.upperBound
        switch values {
        case .explicit(let values):
            return (values.filter { value in value.numericValue.map(domain.contains) ?? (place(value) != nil) }, nil)
        case .dates(let unit, let count):
            guard isDate else { return ticks(.automatic(count: nil), zoom: zoom, calendar: calendar) }
            return (dates(unit, max(1, count), calendar), unit)
        case .stride(let step):
            return isCategorical ? (categories.map { .categorical($0) }, nil) : (multiples(of: abs(step)), nil)
        case .automatic(let count, let minimum):
            if isCategorical {
                let every = max(1, Int((Double(categories.count) / (Double(max(1, count ?? 8)) * zoom)).rounded(.up)))
                return (stride(from: 0, to: categories.count, by: every).map { .categorical(categories[$0]) }, nil)
            }
            let wanted = Int(Double(max(1, count ?? 5)) * zoom)
            if type == .log, high / low >= 10 {
                let first = log10(low).rounded(.up), last = (log10(high) + 1e-9).rounded(.down)
                let every = max(1, ((last - first) / Double(wanted)).rounded(.up))
                return (stride(from: first, through: last, by: every).map { .numeric(pow(10, $0)) }, nil)
            }
            guard isDate else { return (multiples(of: Self.step(from: low, to: high, count: wanted, minimum: minimum)), nil) }
            let steps: [(Calendar.Component, Int, Double)] = [
                (.second, 1, 1), (.second, 5, 5), (.second, 15, 15), (.second, 30, 30),
                (.minute, 1, 60), (.minute, 5, 300), (.minute, 15, 900), (.minute, 30, 1800),
                (.hour, 1, 3600), (.hour, 3, 10800), (.hour, 6, 21600), (.hour, 12, 43200),
                (.day, 1, 86400), (.day, 2, 172_800), (.day, 7, 604_800), (.day, 14, 1_209_600),
                (.month, 1, 2_629_746), (.month, 3, 7_889_238), (.month, 6, 15_778_476),
                (.year, 1, 31_556_952), (.year, 2, 63_113_904), (.year, 5, 157_784_760), (.year, 10, 315_569_520),
                (.year, 25, 788_923_800), (.year, 100, 3_155_695_200),
            ]
            let raw = (high - low) / Double(wanted)
            let step = steps.min { abs(log($0.2 / raw)) < abs(log($1.2 / raw)) }!
            return (dates(step.0, step.1, calendar), step.0)
        }
    }

    private func multiples(of step: Double) -> [_TepChartAxisValue] {
        let low = domain.lowerBound, high = domain.upperBound
        guard step > 0, (high - low) / step <= 10000 else { return [] }
        // A little beyond the ends, where 0.1 + 0.2 isn't 0.3.
        let first = (low / step - 1e-9).rounded(.up), last = (high / step + 1e-9).rounded(.down)
        guard first <= last else { return [] }
        return stride(from: first, through: last, by: 1).map { index in
            let value = index * step
            // 3 * 0.1 is 0.30000000000000004.
            let digits = pow(10, max(0, 6 - log10(step).rounded(.down)))
            let round = (value * digits).rounded() / digits
            return isDate ? .date(Date(timeIntervalSince1970: value)) : .numeric(round.isFinite ? round : value)
        }
    }

    private func dates(_ unit: Calendar.Component, _ count: Int, _ calendar: Calendar) -> [_TepChartAxisValue] {
        let first = Date(timeIntervalSince1970: domain.lowerBound), last = Date(timeIntervalSince1970: domain.upperBound)
        // So that every third month begins with January, and every sixth hour at midnight.
        let around: Calendar.Component = switch unit {
        case .second: .minute
        case .minute: .hour
        case .hour: .day
        case .month, .quarter: .year
        default: unit
        }
        guard var date = calendar.dateInterval(of: count > 1 ? around : unit, for: first)?.start else { return [] }
        if unit == .year, count > 1 {
            let year = calendar.component(.year, from: date)
            date = calendar.date(byAdding: .year, value: -(year % count), to: date) ?? date
        }
        let start = date
        var found: [_TepChartAxisValue] = [], step = 0
        while date <= last, step < 5000 {
            if date >= first { found.append(.date(date)) }
            step += 1
            // From the start each time, so that the 31st doesn't become the 28th for good.
            guard let next = calendar.date(byAdding: unit, value: step * count, to: start), next > date else { break }
            date = next
        }
        return found
    }

    /// What a mark says when the app doesn't.
    static func label(_ value: _TepChartAxisValue, unit: Calendar.Component?) -> String {
        switch value {
        case .date(let date):
            guard let unit else { return value.labelText }
            let template = switch unit {
            case .year: "y"
            case .month, .quarter: "MMM"
            case .day, .weekOfYear, .weekOfMonth, .weekday: "MMMd"
            case .hour: "j"
            case .minute: "jmm"
            default: "jmmss"
            }
            let formatter = DateFormatter()
            formatter.setLocalizedDateFormatFromTemplate(template)
            return formatter.string(from: date)
        case .numeric(let number):
            guard number.rounded() != number else { return value.labelText }
            let text = String(format: "%.6f", number)
            let short = text.reversed().drop { $0 == "0" }.reversed()
            return String(short)
        case .categorical(let name): return name
        }
    }
}

/// One axis as it is drawn: the places of its marks, and the room that its labels need.
struct TepChartAxisLayout {
    struct Mark {
        var tick: TepChartTick
        var label: String
        var parts: [_TepChartAxisPart]
    }
    var marks: [(isOpposite: Bool, marks: [Mark])]

    static let fontSize = 10.0

    init(_ axis: TepChartAxis, scale: TepChartScale, zoom: Double = 1) {
        marks = axis.marks.map { marks in
            let (values, unit) = scale.ticks(marks.values, zoom: zoom)
            return (marks.isOpposite, values.enumerated().map { index, value in
                let tick = TepChartTick(value: value, index: index, count: values.count)
                return Mark(tick: tick, label: TepChartScale.label(value, unit: unit), parts: marks.parts(tick))
            })
        }
    }

    /// About the size of a text. Nothing measures one before it is drawn.
    static func size(_ lines: [_DrawnText]) -> (width: Double, height: Double) {
        lines.reduce(into: (0, 0)) { size, line in
            let font = line.size ?? fontSize
            size.0 = max(size.0, Double(line.text.count) * font * 0.56)
            size.1 += font * 1.25
        }
    }

    /// As it is shown, which may be on its side.
    static func size(of label: _TepChartAxisLabel, in mark: Mark) -> (width: Double, height: Double) {
        let size = size(lines(of: label, in: mark))
        return label.quarterTurns == 0 ? size : (size.height, size.width)
    }

    static func lines(of label: _TepChartAxisLabel, in mark: Mark) -> [_DrawnText] {
        let lines = label.lines ?? [_DrawnText(label.format?(mark.tick.value) ?? mark.label)]
        return lines.map { line in
            var line = line
            line.color = line.color ?? label.color ?? TepCore.Color.secondary
            line.size = line.size ?? label.size ?? fontSize
            return line
        }
    }

    /// How much the ticks and labels need at one side of the chart.
    func room(isOpposite: Bool, isVertical: Bool) -> Double {
        var room = 0.0
        for (side, marks) in marks where side == isOpposite {
            var tickLength = 0.0, label = 0.0, past = 0.0
            for mark in marks {
                for part in mark.parts {
                    switch part.plain.part {
                    case .gridLine, .moved: break
                    case .tick(_, let length, _, _):
                        tickLength = max(tickLength, length.besideLabel)
                        past = max(past, length.reach(label: 0, longest: 0) - length.besideLabel)
                    case .label(let own):
                        let size = Self.size(of: own, in: mark)
                        guard size.width > 0 else { continue }
                        label = max(label, (isVertical ? size.width : size.height) + (own.spacing ?? 4))
                    }
                }
            }
            room = max(room, tickLength + label + past)
        }
        return room
    }

    @MainActor
    func draw(
        scale: TepChartScale, plot: CGRect, isVertical: Bool, hasLines: Bool = true, hasLabels: Bool = true, window: CGRect? = nil,
        into context: inout TepCore.GraphicsContext
    ) {
        let gridColor = TepCore.Color(red: 0.5, green: 0.5, blue: 0.55, opacity: 0.3)
        for (isOpposite, marks) in marks {
            let places = marks.map { scale.place($0.tick.value) }
            let edge = isVertical ? (isOpposite ? plot.maxX : plot.minX) : (isOpposite ? plot.minY : plot.maxY)
            // Away from the plot.
            let away = isOpposite == isVertical ? 1.0 : -1.0
            var ends: [Double] = []
            /// From the plot to the end of a mark's label.
            func reach(_ mark: Mark) -> Double {
                mark.parts.map { part in
                    guard case .label(let label) = part.plain.part else { return 0 }
                    let size = Self.size(of: label, in: mark)
                    return size.width > 0 ? (isVertical ? size.width : size.height) + (label.spacing ?? 4) : 0
                }.max() ?? 0
            }
            let longest = marks.map(reach).max() ?? 0
            for (index, mark) in marks.enumerated() {
                guard let place = places[index] else { continue }
                // Far outside of what is drawn. A long label or one that overlaps can still reach into it.
                if let window, place < (isVertical ? window.minY : window.minX) - 300 || place > (isVertical ? window.maxY : window.maxX) + 300 { continue }
                // To the middle between this mark and the next. The last is as far from it as the one before.
                func moved(_ isCentered: Bool?) -> Double {
                    if scale.isCategorical {
                        // A line is between two categories, and a label in the middle of one.
                        return isCentered == false ? place - scale.band / 2 * (scale.end < scale.start ? -1 : 1) : place
                    }
                    guard isCentered == true, places.count > 1 else { return place }
                    let from = index + 1 < places.count ? index : index - 1
                    guard let one = places[from], let two = places[from + 1] else { return place }
                    return place + (two - one) / 2
                }
                func line(_ from: Double, _ to: Double, at place: Double, _ stroke: TepCore.StrokeStyle?, _ color: TepCore.Color?) {
                    var path = TepCore.Path()
                    path.move(to: isVertical ? CGPoint(x: from, y: place) : CGPoint(x: place, y: from))
                    path.addLine(to: isVertical ? CGPoint(x: to, y: place) : CGPoint(x: place, y: to))
                    context.stroke(path, with: .color(color ?? gridColor), style: stroke ?? TepCore.StrokeStyle(lineWidth: 1))
                }
                var tickLength = 0.0
                for case .tick(_, let length, _, _) in mark.parts.map(\.plain.part) { tickLength = max(tickLength, length.besideLabel) }
                for part in mark.parts {
                    let (part, offset) = part.plain
                    if offset != .zero { context.translateBy(x: offset.width, y: offset.height) }
                    defer { if offset != .zero { context.translateBy(x: -offset.width, y: -offset.height) } }
                    switch part {
                    case .moved: break
                    case .gridLine(let isCentered, let stroke, let color):
                        guard hasLines else { continue }
                        let place = moved(isCentered ?? false)
                        isVertical ? line(plot.minX, plot.maxX, at: place, stroke, color) : line(plot.minY, plot.maxY, at: place, stroke, color)
                    case .tick(let isCentered, let length, let stroke, let color):
                        guard hasLabels else { continue }
                        line(edge, edge + away * length.reach(label: reach(mark), longest: longest), at: moved(isCentered ?? false), stroke, color)
                    case .label(let label):
                        guard hasLabels else { continue }
                        let lines = Self.lines(of: label, in: mark), size = Self.size(of: label, in: mark)
                        var place = moved(label.isCentered ?? scale.isCategorical)
                        guard size.width > 0 else { continue }
                        let half = (isVertical ? size.height : size.width) / 2
                        let limits = isVertical ? plot.minY...plot.maxY : plot.minX...plot.maxX
                        // A centered label of the last mark would be outside of the plot.
                        guard place >= limits.lowerBound - 1, place <= limits.upperBound + 1 else { continue }
                        if let anchor = label.anchor {
                            // Beside the line, or in the middle of it.
                            let part = isVertical ? anchor.y : anchor.x
                            place += (0.5 - part) * 2 * (half + 4)
                        } else if !isVertical {
                            // Not cut off at the end of the chart.
                            place = min(place, max(limits.upperBound + (window == nil ? 12 : 0) - half, limits.lowerBound))
                            // What scrolls ends at the plot.
                            if window != nil { place = max(place, limits.lowerBound + half) }
                        }
                        // One that would lie on the one before is left out.
                        if !label.allowsOverlap, ends.contains(where: { abs($0 - place) < half * 2 + label.minimumSpacing }) { continue }
                        ends.append(place)
                        let gap = edge + away * (tickLength + (label.spacing ?? 4))
                        if label.quarterTurns != 0 {
                            var turned = context
                            turned.translateBy(
                                x: isVertical ? gap + away * size.width / 2 : place, y: isVertical ? place : gap + away * size.height / 2)
                            turned.rotate(by: .degrees(90 * Double(label.quarterTurns)))
                            Self.draw(lines, at: .zero, anchor: .center, into: &turned)
                        } else if isVertical {
                            Self.draw(lines, at: CGPoint(x: gap, y: place), anchor: isOpposite ? .leading : .trailing, into: &context)
                        } else {
                            Self.draw(lines, at: CGPoint(x: place, y: gap), anchor: isOpposite ? .bottom : .top, into: &context)
                        }
                    }
                }
            }
        }
    }

    /// Draws lines below each other, all of them with their `anchor` at `point`.
    @MainActor
    static func draw(_ lines: [_DrawnText], at point: CGPoint, anchor: TepCore.UnitPoint, into context: inout TepCore.GraphicsContext) {
        var y = Double(point.y) - size(lines).height * anchor.y
        for line in lines {
            let font = line.size ?? fontSize, height = font * 1.25
            var text = TepCore.Text(verbatim: line.text).font(.system(size: font))
            if line.isBold { text = text.bold() }
            text = text.foregroundColor(line.color ?? .primary)
            context.draw(text, at: CGPoint(x: Double(point.x), y: y + height * anchor.y), anchor: anchor)
            y += height
        }
    }
}
