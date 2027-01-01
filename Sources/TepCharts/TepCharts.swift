import Foundation

#if (os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts)
@_exported import Charts
#else
import TepCore

// Swift Charts-compatible declarative charting surface backed by `TepChartRenderer`
// and `TepCore.Canvas` on Android, Windows, and Linux.

public typealias InterpolationMethod = _TepChartInterpolationMethod

public enum MarkDimension: Equatable, Hashable, Sendable, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral {
    case automatic
    case fixed(CGFloat)
    case ratio(CGFloat)
    case inset(CGFloat)

    nonisolated public init(integerLiteral value: Int) { self = .fixed(CGFloat(value)) }
    nonisolated public init(floatLiteral value: Double) { self = .fixed(CGFloat(value)) }
}

public enum MarkStackingMethod: String, Equatable, Hashable, Sendable {
    case standard
    case unstacked
    case normalized
    case center
}

public enum AnnotationPosition: String, Equatable, Hashable, Sendable {
    case automatic
    case top
    case bottom
    case leading
    case trailing
    case overlay
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing
}

extension MarkDimension {
    nonisolated var thickness: _TepChartMarkEntry.Thickness {
        switch self {
        case .automatic: .automatic
        case .fixed(let size): .fixed(Double(size))
        case .ratio(let ratio): .ratio(Double(ratio))
        case .inset(let inset): .inset(Double(inset))
        }
    }
}

extension MarkStackingMethod {
    nonisolated var stacking: _TepChartMarkEntry.Stacking {
        switch self {
        case .standard: .standard
        case .unstacked: .unstacked
        case .normalized: .normalized
        case .center: .center
        }
    }
}

extension _TepChartMarkEntry {
    /// A mark of `kind` at the values that it has.
    nonisolated static func mark<X: Plottable, Y: Plottable>(
        _ kind: TepChartMarkKind, x: PlottableValue<X>? = nil, xStart: PlottableValue<X>? = nil, xEnd: PlottableValue<X>? = nil,
        y: PlottableValue<Y>? = nil, yStart: PlottableValue<Y>? = nil, yEnd: PlottableValue<Y>? = nil
    ) -> _TepChartMarkEntry {
        var entry = _TepChartMarkEntry(
            kind: kind, xLabel: (x ?? xEnd)?.label, x: x?.axisValue, xEnd: xEnd?.axisValue,
            yLabel: (y ?? yEnd)?.label, y: y?.axisValue, yStart: yStart?.axisValue, yEnd: yEnd?.axisValue
        )
        entry.xStart = xStart?.axisValue
        entry.xUnit = x?.unit
        entry.yUnit = y?.unit
        if kind == .bar, x?.axisEnd != nil, y?.axisEnd != nil { entry.kind = .rectangle }
        if let end = x?.axisEnd { entry.setRange(from: x?.axisValue, to: end, isX: true) }
        if let end = y?.axisEnd { entry.setRange(from: y?.axisValue, to: end, isX: false) }
        return entry
    }

    /// Rectangles and rules go from one end to the other, bars are as wide as the range, and the others are in its middle.
    private nonisolated mutating func setRange(from start: _TepChartAxisValue?, to end: _TepChartAxisValue, isX: Bool) {
        if kind == .rectangle || kind == .rule {
            if isX { (x, xStart, xEnd) = (nil, start, end) } else { (y, yStart, yEnd) = (nil, start, end) }
            return
        }
        guard let low = start?.numericValue, let high = end.numericValue, low <= high else { return }
        let middle = (low + high) / 2
        let value: _TepChartAxisValue = if case .date = end { .date(Date(timeIntervalSince1970: middle)) } else { .numeric(middle) }
        if isX { (x, xSpan) = (value, low...high) } else { (y, ySpan) = (value, low...high) }
    }
}

/// Marks of a chart. An app's own have a `body` of others.
@MainActor @preconcurrency public protocol ChartContent {
    associatedtype Body: ChartContent
    @ChartContentBuilder var body: Body { get }
    nonisolated var _tepChartEntries: [_TepChartMarkEntry] { get }
}

extension ChartContent {
    nonisolated public var _tepChartEntries: [_TepChartMarkEntry] {
        nonisolated(unsafe) let content = self
        return MainActor.assumeIsolated { content.body._tepChartEntries }
    }
}

/// Marks that are drawn themselves.
public protocol _PrimitiveChartContent: ChartContent {}

extension _PrimitiveChartContent {
    public var body: EmptyChartContent { return EmptyChartContent() }
}

public struct EmptyChartContent: ChartContent, Sendable {
    public var body: EmptyChartContent { return self }
    public var _tepChartEntries: [_TepChartMarkEntry] { [] }
    nonisolated public init() {}
}

public struct AnyChartContent: _PrimitiveChartContent, Sendable {
    public let _tepChartEntries: [_TepChartMarkEntry]
    nonisolated package init(_ entries: [_TepChartMarkEntry]) {
        self._tepChartEntries = entries
    }
    nonisolated public init<C: ChartContent>(erasing content: C) { self.init(content) }

    nonisolated public init<C: ChartContent>(_ content: C) {
        self._tepChartEntries = content._tepChartEntries
    }
}

@resultBuilder
public struct ChartContentBuilder {
    nonisolated public static func buildExpression<C: ChartContent>(_ expression: C) -> AnyChartContent {
        AnyChartContent(expression._tepChartEntries)
    }

    nonisolated public static func buildBlock() -> EmptyChartContent {
        EmptyChartContent()
    }

    nonisolated public static func buildPartialBlock<C: ChartContent>(first: C) -> AnyChartContent {
        AnyChartContent(first._tepChartEntries)
    }

    nonisolated public static func buildPartialBlock<C: ChartContent>(
        accumulated: AnyChartContent,
        next: C
    ) -> AnyChartContent {
        AnyChartContent(accumulated._tepChartEntries + next._tepChartEntries)
    }

    nonisolated public static func buildOptional(_ component: AnyChartContent?) -> AnyChartContent {
        component ?? AnyChartContent([])
    }

    nonisolated public static func buildEither(first component: AnyChartContent) -> AnyChartContent {
        component
    }

    nonisolated public static func buildEither(second component: AnyChartContent) -> AnyChartContent {
        component
    }

    nonisolated public static func buildArray(_ components: [AnyChartContent]) -> AnyChartContent {
        AnyChartContent(components.flatMap(\._tepChartEntries))
    }

    nonisolated public static func buildLimitedAvailability<C: ChartContent>(_ component: C) -> AnyChartContent {
        AnyChartContent(component._tepChartEntries)
    }
}

/// Chart-scoped `ForEach` allowing `Chart { ForEach(items) { BarMark(...) } }` without colliding
/// with `TepCore.ForEach` (whose `Content` is constrained to `View`).
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content: ChartContent>: _PrimitiveChartContent {
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        @ChartContentBuilder content: (Data.Element) -> Content
    ) {
        _ = id
        self._tepChartEntries = data.flatMap { content($0)._tepChartEntries }
    }

    nonisolated public init(
        _ data: Data,
        @ChartContentBuilder content: (Data.Element) -> Content
    ) where Data.Element: Identifiable, Data.Element.ID == ID {
        self._tepChartEntries = data.flatMap { content($0)._tepChartEntries }
    }

    nonisolated public init(
        _ data: Range<Int>,
        @ChartContentBuilder content: (Int) -> Content
    ) where Data == Range<Int>, ID == Int {
        self._tepChartEntries = data.flatMap { content($0)._tepChartEntries }
    }
}

// MARK: - Marks

public struct BarMark: _PrimitiveChartContent, Sendable {
    public var _tepChartEntries: [_TepChartMarkEntry]

    /// Stands on x, or lies along it if only y is a category.
    nonisolated public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>,
        width: MarkDimension = .automatic, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard
    ) {
        var entry = _TepChartMarkEntry.mark(.bar, x: x, y: y)
        entry.thickness = width == .automatic ? height.thickness : width.thickness
        entry.stacking = stacking.stacking
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic
    ) {
        var entry = _TepChartMarkEntry.mark(.bar, x: x, yStart: yStart, yEnd: yEnd)
        entry.thickness = width.thickness
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic
    ) {
        var entry = _TepChartMarkEntry.mark(.bar, xStart: xStart, xEnd: xEnd, y: y)
        entry.thickness = height.thickness
        _tepChartEntries = [entry]
    }

    // Without a value on the other axis a bar is as thick as the plot. Its edges there can be points from the left or top.

    /// A length along x if the value is a number, or a bar at a category or date.
    nonisolated public init<X: Plottable>(
        x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard
    ) {
        var entry = _TepChartMarkEntry.mark(.bar, x: x, y: nil as PlottableValue<Double>?)
        (entry.thickness, entry.stacking) = (width.thickness, stacking.stacking)
        entry.details.edges = .init(yStart: yStart, yEnd: yEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init<Y: Plottable>(
        xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard
    ) {
        var entry = _TepChartMarkEntry.mark(.bar, x: nil as PlottableValue<Double>?, y: y)
        (entry.thickness, entry.stacking) = (height.thickness, stacking.stacking)
        entry.details.edges = .init(xStart: xStart, xEnd: xEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil
    ) {
        var entry = _TepChartMarkEntry.mark(.bar, xStart: xStart, xEnd: xEnd, y: nil as PlottableValue<Double>?)
        entry.details.edges = .init(yStart: yStart, yEnd: yEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init<Y: Plottable>(
        xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>
    ) {
        var entry = _TepChartMarkEntry.mark(.bar, x: nil as PlottableValue<Double>?, yStart: yStart, yEnd: yEnd)
        entry.details.edges = .init(xStart: xStart, xEnd: xEnd)
        _tepChartEntries = [entry]
    }
}

public struct RectangleMark: _PrimitiveChartContent, Sendable {
    public var _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic
    ) {
        var entry = _TepChartMarkEntry.mark(.rectangle, x: x, y: y)
        entry.thickness = width.thickness
        entry.height = height.thickness
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>
    ) {
        _tepChartEntries = [.mark(.rectangle, xStart: xStart, xEnd: xEnd, yStart: yStart, yEnd: yEnd)]
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic
    ) {
        var entry = _TepChartMarkEntry.mark(.rectangle, xStart: xStart, xEnd: xEnd, y: y)
        entry.height = height.thickness
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic
    ) {
        var entry = _TepChartMarkEntry.mark(.rectangle, x: x, yStart: yStart, yEnd: yEnd)
        entry.thickness = width.thickness
        _tepChartEntries = [entry]
    }

    // Numbers that aren't values are points from the left or upper edge of the plot. Without one, the mark goes to the edge.

    nonisolated public init<X: Plottable>(
        x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic
    ) {
        var entry = _TepChartMarkEntry.mark(.rectangle, x: x, y: nil as PlottableValue<Double>?)
        entry.thickness = width.thickness
        entry.details.edges = .init(yStart: yStart, yEnd: yEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init<Y: Plottable>(
        xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic
    ) {
        var entry = _TepChartMarkEntry.mark(.rectangle, x: nil as PlottableValue<Double>?, y: y)
        entry.height = height.thickness
        entry.details.edges = .init(xStart: xStart, xEnd: xEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil
    ) {
        var entry = _TepChartMarkEntry.mark(.rectangle, xStart: xStart, xEnd: xEnd, y: nil as PlottableValue<Double>?)
        entry.details.edges = .init(yStart: yStart, yEnd: yEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init<Y: Plottable>(
        xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>
    ) {
        var entry = _TepChartMarkEntry.mark(.rectangle, x: nil as PlottableValue<Double>?, yStart: yStart, yEnd: yEnd)
        entry.details.edges = .init(xStart: xStart, xEnd: xEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        var entry = _TepChartMarkEntry(kind: .rectangle)
        entry.details.edges = .init(xStart: xStart, xEnd: xEnd, yStart: yStart, yEnd: yEnd)
        _tepChartEntries = [entry]
    }
}

public struct LineMark: _PrimitiveChartContent, Sendable {
    public var _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {
        _tepChartEntries = [.mark(.line, x: x, y: y)]
    }

    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>
    ) {
        var entry = _TepChartMarkEntry.mark(.line, x: x, y: y)
        entry.series = series.axisValue.labelText
        _tepChartEntries = [entry]
    }
}

public struct AreaMark: _PrimitiveChartContent, Sendable {
    public var _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>, stacking: MarkStackingMethod = .standard
    ) {
        var entry = _TepChartMarkEntry.mark(.area, x: x, y: y)
        entry.stacking = stacking.stacking
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(
        x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>, stacking: MarkStackingMethod = .standard
    ) {
        self.init(x: x, y: y, stacking: stacking)
        _tepChartEntries[0].series = series.axisValue.labelText
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>
    ) {
        _tepChartEntries = [.mark(.area, x: x, yStart: yStart, yEnd: yEnd)]
    }

    /// Lies along y.
    nonisolated public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>
    ) {
        _tepChartEntries = [.mark(.area, xStart: xStart, xEnd: xEnd, y: y)]
    }

    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, series: PlottableValue<S>
    ) {
        self.init(x: x, yStart: yStart, yEnd: yEnd)
        _tepChartEntries[0].series = series.axisValue.labelText
    }

    nonisolated public init<X: Plottable, Y: Plottable, S: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>
    ) {
        self.init(xStart: xStart, xEnd: xEnd, y: y)
        _tepChartEntries[0].series = series.axisValue.labelText
    }
}

public struct PointMark: _PrimitiveChartContent, Sendable {
    public var _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {
        _tepChartEntries = [.mark(.point, x: x, y: y)]
    }

    /// `y` is in points from the upper edge of the plot; without one the points are in its middle.
    nonisolated public init<X: Plottable>(x: PlottableValue<X>, y: CGFloat? = nil) {
        var entry = _TepChartMarkEntry.mark(.point, x: x, y: nil as PlottableValue<Double>?)
        entry.details.edges = .init(yStart: y)
        _tepChartEntries = [entry]
    }

    /// `x` is in points from the left edge of the plot; without one the points are in its middle.
    nonisolated public init<Y: Plottable>(x: CGFloat? = nil, y: PlottableValue<Y>) {
        var entry = _TepChartMarkEntry.mark(.point, x: nil as PlottableValue<Double>?, y: y)
        entry.details.edges = .init(xStart: x)
        _tepChartEntries = [entry]
    }
}

public struct RuleMark: _PrimitiveChartContent, Sendable {
    public var _tepChartEntries: [_TepChartMarkEntry]

    /// The ends are points from the left edge of the plot.
    nonisolated public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>) {
        var entry = _TepChartMarkEntry.mark(.rule, x: nil as PlottableValue<Double>?, y: y)
        entry.details.edges = .init(xStart: xStart, xEnd: xEnd)
        _tepChartEntries = [entry]
    }

    /// The ends are points from the upper edge of the plot.
    nonisolated public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        var entry = _TepChartMarkEntry.mark(.rule, x: x, y: nil as PlottableValue<Double>?)
        entry.details.edges = .init(yStart: yStart, yEnd: yEnd)
        _tepChartEntries = [entry]
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>
    ) {
        _tepChartEntries = [.mark(.rule, xStart: xStart, xEnd: xEnd, y: y)]
    }

    nonisolated public init<X: Plottable, Y: Plottable>(
        x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>
    ) {
        _tepChartEntries = [.mark(.rule, x: x, yStart: yStart, yEnd: yEnd)]
    }
}

public struct SectorMark: _PrimitiveChartContent, Sendable {
    public var _tepChartEntries: [_TepChartMarkEntry]

    /// The radii are parts of the chart's, points, or points less than the chart's.
    nonisolated public init<A: Plottable>(
        angle: PlottableValue<A>, innerRadius: MarkDimension = .automatic, outerRadius: MarkDimension = .automatic, angularInset: CGFloat? = nil
    ) {
        var entry = _TepChartMarkEntry(kind: .sector, yLabel: angle.label, angle: angle.axisValue.numericValue ?? 0, angularInset: Double(angularInset ?? 0))
        (entry.thickness, entry.height) = (innerRadius.thickness, outerRadius.thickness)
        _tepChartEntries = [entry]
    }
}

// MARK: - ChartContent Modifiers

/// What becomes of an annotation that would reach out of the chart.
public struct AnnotationOverflowResolution: Sendable {
    public struct Boundary: Sendable {
        let limits: TepChartAnnotation.Limits
        public static let automatic = Boundary(limits: .chart)
        public static let chart = Boundary(limits: .chart)
        public static let plot = Boundary(limits: .plot)
    }

    public struct Strategy: Sendable {
        let limits: TepChartAnnotation.Limits
        /// The plot gets smaller so that there is room.
        var pads = false
        public static let automatic = Strategy(limits: .chart, pads: true)
        /// It is moved until it is in the chart.
        public static let fit = Strategy(limits: .chart)
        public static func fit(to boundary: Boundary) -> Strategy { Strategy(limits: boundary.limits) }
        public static let padScale = Strategy(limits: .chart, pads: true)
        public static let disabled = Strategy(limits: .none)
    }

    public static let automatic = AnnotationOverflowResolution()

    let x: Strategy
    let y: Strategy
    nonisolated public init(x: Strategy = .automatic, y: Strategy = .automatic) { (self.x, self.y) = (x, y) }
}

public extension ChartContent {
    nonisolated func foregroundStyle(_ color: Color) -> AnyChartContent {
        AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.color = color
            copy.details.paint = nil
            return copy
        })
    }

    nonisolated func foregroundStyle<S: ShapeStyle>(_ style: S) -> AnyChartContent {
        let color = (style as? Color) ?? style._resolvedColorValue.map { Color($0) } ?? Color.accentColor
        let content = foregroundStyle(color), shading = GraphicsContext.Shading.style(style)
        guard shading != .color(color) else { return content }
        let paint = TepChartPaint(shading)
        return content.detailed { $0.paint = paint }
    }

    nonisolated func foregroundStyle<V: Plottable>(by value: PlottableValue<V>) -> AnyChartContent {
        let key = value.axisValue
        return AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.setForeground(key)
            return copy
        })
    }

    /// Bars with different values are side by side. `span` is the room for all of them, across which they always are.
    nonisolated func position<V: Plottable>(by value: PlottableValue<V>, axis: Axis? = nil, span: MarkDimension = .automatic) -> AnyChartContent {
        let group = value.axisValue.labelText
        return AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.positionGroup = group
            copy.details.span = span.thickness
            return copy
        })
    }

    nonisolated func lineStyle(_ style: StrokeStyle) -> AnyChartContent {
        AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.lineWidth = Double(style.lineWidth)
            copy.dash = style.dash
            copy.lineStyle = style
            return copy
        })
    }

    nonisolated func interpolationMethod(_ method: InterpolationMethod) -> AnyChartContent {
        AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.interpolation = method
            return copy
        })
    }

    nonisolated func symbol<S: ChartSymbolShape>(_ symbol: S) -> AnyChartContent {
        let shape = TepChartShape(of: symbol)
        return AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.symbol = shape
            return copy
        })
    }

    nonisolated func symbol<V: Plottable>(by value: PlottableValue<V>) -> AnyChartContent {
        let group = value.axisValue.labelText
        return AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.symbolGroup = group
            return copy
        })
    }

    nonisolated func symbolSize(_ size: CGFloat) -> AnyChartContent {
        let r = max(2.0, sqrt(max(1.0, Double(size))))
        return AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.symbolSize = r
            return copy
        })
    }

    /// `style` makes no difference: corners are parts of circles.
    nonisolated func cornerRadius(_ radius: CGFloat, style: RoundedCornerStyle = .continuous) -> AnyChartContent {
        AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.cornerRadius = Double(radius)
            copy.hasCornerRadius = true
            return copy
        })
    }

    nonisolated func opacity(_ opacity: Double) -> AnyChartContent {
        AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            copy.opacity = opacity
            return copy
        })
    }

    nonisolated func annotation<V: View>(
        position: AnnotationPosition = .automatic,
        alignment: Alignment = .center,
        spacing: CGFloat? = nil,
        overflowResolution: AnnotationOverflowResolution = .init(),
        @ViewBuilder content: () -> V
    ) -> AnyChartContent {
        let place: TepChartAnnotation.Place = switch position {
        case .automatic, .top, .topLeading, .topTrailing: .above
        case .bottom, .bottomLeading, .bottomTrailing: .below
        case .leading: .leading
        case .trailing: .trailing
        case .overlay: .center
        }
        let end: Double = switch position {
        case .topLeading, .bottomLeading: 0
        case .topTrailing, .bottomTrailing: 1
        default: alignment.horizontal == .leading ? 0 : alignment.horizontal == .trailing ? 1 : 0.5
        }
        let content = content(), lines = _drawnText(in: content)
        // Text is drawn at once, which takes far less than a picture.
        let view = _isOnlyText(content) ? nil : TepChartView(content)
        guard !lines.isEmpty || view != nil, var last = _tepChartEntries.last else { return AnyChartContent(_tepChartEntries) }
        last.annotations.append(TepChartAnnotation(
            lines: lines, view: view, place: place, spacing: Double(spacing ?? 3), alignment: end,
            limitsX: overflowResolution.x.limits, limitsY: overflowResolution.y.limits,
            makesRoom: overflowResolution.y.pads
        ))
        return AnyChartContent(_tepChartEntries.dropLast() + [last])
    }
}

// MARK: - Axes, Proxy & Chart View

/// What is in `.chartXAxis { }`, and what is in an `AxisMarks { }`.
public protocol ChartAxisContent {
    nonisolated var _axisMarks: [_TepChartAxisMarks] { get }
    nonisolated var _axisParts: [_TepChartAxisPart] { get }
}

public extension ChartAxisContent {
    nonisolated var _axisMarks: [_TepChartAxisMarks] { [] }
    nonisolated var _axisParts: [_TepChartAxisPart] { [] }
}

public extension ChartAxisContent {
    nonisolated func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyChartAxisContent { offset(CGSize(width: x, height: y)) }
    nonisolated func offset(_ offset: CGSize) -> AnyChartAxisContent {
        AnyChartAxisContent(marks: _axisMarks, parts: _axisParts.map { .moved($0, by: offset) })
    }
}

public typealias AxisContent = ChartAxisContent
public typealias AxisMark = ChartAxisContent
public typealias AxisContentBuilder = ChartAxisContentBuilder
public typealias AxisMarkBuilder = ChartAxisContentBuilder
public typealias AnyAxisContent = AnyChartAxisContent
public typealias AnyAxisMark = AnyChartAxisContent
public typealias AxisMarkPosition = AnnotationPosition

public struct AnyChartAxisContent: ChartAxisContent, Sendable {
    public let _axisMarks: [_TepChartAxisMarks]
    public let _axisParts: [_TepChartAxisPart]

    nonisolated public init() {
        _axisMarks = []
        _axisParts = []
    }

    nonisolated public init(erasing content: some ChartAxisContent) { self.init(content) }

    nonisolated public init(_ content: some ChartAxisContent) {
        _axisMarks = content._axisMarks
        _axisParts = content._axisParts
    }

    nonisolated init(marks: [_TepChartAxisMarks], parts: [_TepChartAxisPart]) { (_axisMarks, _axisParts) = (marks, parts) }

    nonisolated init(_ one: AnyChartAxisContent, _ two: AnyChartAxisContent) {
        _axisMarks = one._axisMarks + two._axisMarks
        _axisParts = one._axisParts + two._axisParts
    }
}

public enum AxisMarkPreset: Equatable, Hashable, Sendable {
    case automatic, extended, aligned, inset
}

public struct AxisMarkValues: Equatable, Sendable {
    let values: TepChartAxisValues

    nonisolated init(_ values: TepChartAxisValues) { self.values = values }

    nonisolated public init(desiredCount: Int? = nil, explicitValues: [Double]? = nil) {
        values = explicitValues.map { .explicit($0.map { .numeric($0) }) } ?? .automatic(count: desiredCount)
    }

    nonisolated public static var automatic: AxisMarkValues { AxisMarkValues() }

    nonisolated public static func automatic(
        desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil
    ) -> AxisMarkValues {
        AxisMarkValues(desiredCount: desiredCount)
    }

    /// The values are at least `minimumStride` apart.
    nonisolated public static func automatic<P: BinaryFloatingPoint>(
        minimumStride: P, desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil
    ) -> AxisMarkValues {
        AxisMarkValues(.automatic(count: desiredCount, minimumStride: Double(minimumStride)))
    }

    nonisolated public static func stride<P: Plottable>(
        by step: P, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil
    ) -> AxisMarkValues {
        AxisMarkValues(step.tepChartAxisValue.numericValue.map { .stride($0) } ?? .automatic(count: nil))
    }

    nonisolated public static func stride(
        by component: Calendar.Component, count: Int = 1, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil, calendar: Calendar? = nil
    ) -> AxisMarkValues {
        AxisMarkValues(.dates(component, count: count))
    }
}

public struct AxisValue: Sendable {
    public let index: Int
    public let count: Int
    private let value: _TepChartAxisValue?

    nonisolated public init(
        index: Int = 0,
        count: Int = 1,
        numericValue: Double? = nil,
        dateValue: Date? = nil,
        stringValue: String? = nil
    ) {
        self.index = index
        self.count = count
        value = dateValue.map { .date($0) } ?? numericValue.map { .numeric($0) } ?? stringValue.map { .categorical($0) }
    }

    nonisolated init(_ tick: TepChartTick) {
        index = tick.index
        count = tick.count
        value = tick.value
    }

    nonisolated public func `as`<T>(_ type: T.Type) -> T? { value?.converted(to: type) }
}

extension _TepChartAxisValue {
    nonisolated func converted<T>(to type: T.Type) -> T? { (type as? any Plottable.Type)?.at(self) as? T }
}

public struct AxisValueLabelCollisionResolution: Sendable {
    var allowsOverlap = false
    var minimumSpacing: Double?

    public static var automatic: Self { Self() }
    public static var greedy: Self { Self() }
    /// Of labels with an equal `priority`, the first stays. Here all are equal.
    public static func greedy(priority: Double = 0, minimumSpacing: CGFloat? = nil) -> Self { Self(minimumSpacing: minimumSpacing.map { Double($0) }) }
    /// As measured on macOS, labels lie on each other in full.
    public static var truncate: Self { Self(allowsOverlap: true) }
    public static var disabled: Self { Self(allowsOverlap: true) }
}

public enum AxisValueLabelOrientation: String, Equatable, Hashable, Sendable {
    case automatic
    case horizontal
    case vertical
    case verticalReversed
}

public struct AxisGridLine: ChartAxisContent, Sendable {
    private let centered: Bool?
    private let stroke: StrokeStyle?
    private var color: Color?

    nonisolated public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) {
        self.centered = centered
        self.stroke = stroke
    }

    nonisolated public var _axisParts: [_TepChartAxisPart] { [.gridLine(centered: centered, stroke: stroke, color: color)] }

    nonisolated public func foregroundStyle(_ style: some ShapeStyle) -> AxisGridLine {
        var line = self
        line.color = style._resolvedColorValue.map { Color($0) }
        return line
    }
}

public struct AxisTick: ChartAxisContent, Sendable {
    private let centered: Bool?
    private let length: Length
    private let stroke: StrokeStyle?
    private var color: Color?

    public struct Length: Sendable {
        let length: _TepChartTickLength
        public static var automatic: Length { Length(length: .points(4)) }
        /// Beside the label, as far as that reaches.
        public static var label: Length { label() }
        public static func label(extendPastBy: CGFloat = 0) -> Length { Length(length: .label(past: Double(extendPastBy))) }
        public static var longestLabel: Length { longestLabel() }
        public static func longestLabel(extendPastBy: CGFloat = 0) -> Length { Length(length: .longestLabel(past: Double(extendPastBy))) }
    }

    nonisolated public init(centered: Bool? = nil, length: Length = .automatic, stroke: StrokeStyle? = nil) {
        self.centered = centered
        self.length = length
        self.stroke = stroke
    }

    nonisolated public init(centered: Bool? = nil, length: CGFloat, stroke: StrokeStyle? = nil) {
        self.init(centered: centered, length: Length(length: .points(Double(length))), stroke: stroke)
    }

    nonisolated public var _axisParts: [_TepChartAxisPart] {
        [.tick(centered: centered, length: length.length, stroke: stroke, color: color)]
    }

    nonisolated public func foregroundStyle(_ style: some ShapeStyle) -> AxisTick {
        var tick = self
        tick.color = style._resolvedColorValue.map { Color($0) }
        return tick
    }
}

/// Shows the texts of its content. Other views in it aren't drawn.
public struct AxisValueLabel: ChartAxisContent, Sendable {
    private var label = _TepChartAxisLabel()

    nonisolated public var _axisParts: [_TepChartAxisPart] { [.label(label)] }

    nonisolated public init(
        centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
        collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
        orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil
    ) {
        label.isCentered = centered
        label.anchor = anchor
        label.allowsOverlap = collisionResolution.allowsOverlap
        label.minimumSpacing = collisionResolution.minimumSpacing ?? 0
        label.quarterTurns = orientation == .vertical ? 1 : orientation == .verticalReversed ? -1 : 0
        label.spacing = (horizontalSpacing ?? verticalSpacing).map { Double($0) }
    }

    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(
        _ title: S, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
        collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
        orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil
    ) {
        self.init(
            centered: centered, anchor: anchor, collisionResolution: collisionResolution, orientation: orientation,
            horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing)
        label.lines = [_DrawnText(String(title))]
    }

    nonisolated public init(
        _ titleKey: LocalizedStringKey, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
        collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
        orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil
    ) {
        self.init(
            centered: centered, anchor: anchor, collisionResolution: collisionResolution, orientation: orientation,
            horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing)
        label.lines = [_DrawnText(titleKey.stringValue)]
    }

    nonisolated public init<V: View>(
        centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
        collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
        orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil,
        @ViewBuilder content: () -> V
    ) {
        self.init(
            centered: centered, anchor: anchor, collisionResolution: collisionResolution, orientation: orientation,
            horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing)
        label.lines = _drawnText(in: content())
    }

    nonisolated public init<F: FormatStyle & Sendable>(
        format: F, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
        collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
        orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil
    ) where F.FormatOutput == String {
        self.init(
            centered: centered, anchor: anchor, collisionResolution: collisionResolution, orientation: orientation,
            horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing)
        label.format = { $0.converted(to: F.FormatInput.self).map(format.format) }
    }

    nonisolated public func font(_ font: Font?) -> AxisValueLabel {
        var copy = self
        copy.label.size = font?.pointSize
        return copy
    }

    nonisolated public func foregroundStyle(_ style: some ShapeStyle) -> AxisValueLabel {
        var copy = self
        copy.label.color = style._resolvedColorValue.map { Color($0) }
        return copy
    }
}

public struct AxisMarks: ChartAxisContent, Sendable {
    public let _axisMarks: [_TepChartAxisMarks]

    nonisolated private init(
        _ position: AxisMarkPosition, _ values: TepChartAxisValues, parts: @escaping @Sendable (TepChartTick) -> [_TepChartAxisPart]
    ) {
        _axisMarks = [_TepChartAxisMarks(isOpposite: position == .trailing || position == .top, values: values, parts: parts)]
    }

    /// Lines, ticks and `label`.
    nonisolated private static func usual(_ stroke: StrokeStyle?, _ label: AxisValueLabel = AxisValueLabel()) -> @Sendable (TepChartTick) -> [_TepChartAxisPart] {
        { _ in AxisGridLine(stroke: stroke)._axisParts + AxisTick(stroke: stroke)._axisParts + label._axisParts }
    }

    nonisolated public init(
        preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic,
        values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil
    ) {
        self.init(position, values.values, parts: Self.usual(stroke))
    }

    nonisolated public init<Value: Plottable>(
        preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value], stroke: StrokeStyle? = nil
    ) {
        self.init(position, .explicit(values.map(\.tepChartAxisValue)), parts: Self.usual(stroke))
    }

    nonisolated public init<F: FormatStyle & Sendable>(
        format: F, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic,
        values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil
    ) where F.FormatOutput == String {
        self.init(position, values.values, parts: Self.usual(stroke, AxisValueLabel(format: format)))
    }

    nonisolated public init<F: FormatStyle & Sendable, Value: Plottable>(
        format: F, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic,
        values: [Value], stroke: StrokeStyle? = nil
    ) where F.FormatOutput == String {
        self.init(position, .explicit(values.map(\.tepChartAxisValue)), parts: Self.usual(stroke, AxisValueLabel(format: format)))
    }

    nonisolated public init<A: ChartAxisContent>(
        preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic,
        @ChartAxisContentBuilder content: @escaping (AxisValue) -> A
    ) {
        nonisolated(unsafe) let parts = { content(AxisValue($0))._axisParts }
        self.init(position, values.values, parts: { parts($0) })
    }

    nonisolated public init<A: ChartAxisContent>(
        preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic,
        @ChartAxisContentBuilder content: @escaping () -> A
    ) {
        self.init(preset: preset, position: position, values: values) { _ in content() }
    }

    nonisolated public init<A: ChartAxisContent, Value: Plottable>(
        preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value],
        @ChartAxisContentBuilder content: @escaping () -> A
    ) {
        self.init(preset: preset, position: position, values: values) { _ in content() }
    }

    nonisolated public init<A: ChartAxisContent, Value: Plottable>(
        preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value],
        @ChartAxisContentBuilder content: @escaping (AxisValue) -> A
    ) {
        nonisolated(unsafe) let parts = { content(AxisValue($0))._axisParts }
        self.init(position, .explicit(values.map(\.tepChartAxisValue)), parts: { parts($0) })
    }
}

/// Turns places in a chart's plot into values, and values into places.
public struct ChartProxy: Sendable {
    /// Of the whole plot, also of what isn't scrolled to.
    public let plotSize: CGSize
    public let plotFrame: Anchor<CGRect>?
    /// The part of the chart in which the plot shows.
    public let plotContainerFrame: Anchor<CGRect>?
    let x: TepChartScale
    let y: TepChartScale
    /// The sum of the sectors.
    private var total = 0.0
    nonisolated(unsafe) private var selection = ChartSelection()
    /// For the looks of values.
    var styled: (entries: [_TepChartMarkEntry], configuration: _TepChartConfiguration)?

    nonisolated public init(
        plotSize: CGSize = CGSize(width: 300, height: 200),
        xDomain: ClosedRange<Double>? = nil,
        yDomain: ClosedRange<Double>? = nil
    ) {
        self.plotSize = plotSize
        plotFrame = Anchor<CGRect>._make(frame: CGRect(origin: .zero, size: plotSize), source: .bounds)
        plotContainerFrame = plotFrame
        var x = TepChartScale(values: [], fixed: xDomain ?? 0...1, order: nil, includesZero: false, rounds: false), y = x
        (x.start, x.end) = (0, plotSize.width)
        y.domain = yDomain ?? 0...1
        (y.start, y.end) = (plotSize.height, 0)
        (self.x, self.y) = (x, y)
    }

    /// For a chart whose own frame on the screen is `frame`, and whose plot is scrolled by `scrolled`.
    nonisolated init(
        _ layout: TepChartLayout, _ entries: [_TepChartMarkEntry] = [], in frame: CGRect, scrolled: CGPoint = .zero, select: ChartSelection = ChartSelection()
    ) {
        let plot = layout.plot
        plotSize = plot.size
        plotFrame = Anchor<CGRect>._make(frame: plot.offsetBy(dx: frame.minX - scrolled.x, dy: frame.minY - scrolled.y), source: .bounds)
        plotContainerFrame = Anchor<CGRect>._make(frame: layout.viewport.offsetBy(dx: frame.minX, dy: frame.minY), source: .bounds)
        total = entries.reduce(0) { $0 + ($1.kind == .sector ? max(0, $1.angle ?? 0) : 0) }
        selection = select
        var x = layout.x, y = layout.y
        (x.start, x.end) = (x.start - plot.minX, x.end - plot.minX)
        (y.start, y.end) = (y.start - plot.minY, y.end - plot.minY)
        (self.x, self.y) = (x, y)
    }

    public var plotAreaSize: CGSize { plotSize }
    public var plotAreaFrame: Anchor<CGRect> { plotFrame! }

    nonisolated public func value<T: Plottable>(atX position: CGFloat, as type: T.Type = T.self) -> T? {
        x.value(at: Double(position))?.converted(to: type)
    }

    nonisolated public func value<T: Plottable>(atY position: CGFloat, as type: T.Type = T.self) -> T? {
        y.value(at: Double(position))?.converted(to: type)
    }

    nonisolated public func value<X: Plottable, Y: Plottable>(at position: CGPoint, as type: (X, Y).Type = (X, Y).self) -> (X, Y)? {
        guard let x: X = value(atX: position.x), let y: Y = value(atY: position.y) else { return nil }
        return (x, y)
    }

    nonisolated public func position<P: Plottable>(forX value: P) -> CGFloat? { x.place(value.tepChartAxisValue).map { CGFloat($0) } }
    nonisolated public func position<P: Plottable>(forY value: P) -> CGFloat? { y.place(value.tepChartAxisValue).map { CGFloat($0) } }

    nonisolated public func position<X: Plottable, Y: Plottable>(for value: (x: X, y: Y)) -> CGPoint? {
        guard let x = position(forX: value.x), let y = position(forY: value.y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// What a category has for itself. A number has no width.
    nonisolated public func positionRange<P: Plottable>(forX value: P) -> ClosedRange<CGFloat>? { Self.range(x, value) }
    nonisolated public func positionRange<P: Plottable>(forY value: P) -> ClosedRange<CGFloat>? { Self.range(y, value) }

    nonisolated public func positionRange<X: Plottable, Y: Plottable>(for value: (x: X, y: Y)) -> CGRect? {
        guard let x = positionRange(forX: value.x), let y = positionRange(forY: value.y) else { return nil }
        return CGRect(x: x.lowerBound, y: y.lowerBound, width: x.upperBound - x.lowerBound, height: y.upperBound - y.lowerBound)
    }

    nonisolated private static func range<P: Plottable>(_ scale: TepChartScale, _ value: P) -> ClosedRange<CGFloat>? {
        guard let place = scale.place(value.tepChartAxisValue) else { return nil }
        let half = scale.isCategorical ? scale.band / 2 : 0
        return CGFloat(place - half)...CGFloat(place + half)
    }

    /// The ends of an axis of numbers or dates, or all categories.
    nonisolated public func xDomain<P: Plottable>(dataType: P.Type) -> [P] { Self.domain(x) }
    nonisolated public func yDomain<P: Plottable>(dataType: P.Type) -> [P] { Self.domain(y) }

    nonisolated private static func domain<P: Plottable>(_ scale: TepChartScale) -> [P] {
        if scale.isCategorical { return scale.categories.compactMap { _TepChartAxisValue.categorical($0).converted(to: P.self) } }
        return [scale.domain.lowerBound, scale.domain.upperBound].compactMap { number in
            (scale.isDate ? _TepChartAxisValue.date(Date(timeIntervalSince1970: number)) : .numeric(number)).converted(to: P.self)
        }
    }

    /// Clockwise from the top.
    nonisolated public func angle(at position: CGPoint) -> Angle {
        let turn = atan2(Double(position.x - plotSize.width / 2), Double(plotSize.height / 2 - position.y))
        return .radians(turn < 0 ? turn + 2 * .pi : turn)
    }

    nonisolated public func value<P: Plottable>(atAngle angle: Angle, as type: P.Type = P.self) -> P? { value(atAngle: angle).converted(to: type) }
    nonisolated private func value(atAngle angle: Angle) -> _TepChartAxisValue { .numeric(angle.degrees / 360 * total) }

    // These set what the app gave to `chartXSelection` and the others.

    nonisolated public func selectXValue(at xPosition: CGFloat) { Self.select(x, xPosition, selection.xValue) }
    nonisolated public func selectYValue(at yPosition: CGFloat) { Self.select(y, yPosition, selection.yValue) }
    nonisolated public func selectAngleValue(at angle: Angle) { for select in selection.angle { select(value(atAngle: angle)) } }

    nonisolated public func selectXRange(from: CGFloat, to: CGFloat) {
        for select in selection.xRange { select(Self.ends(x, from, to)) }
    }

    nonisolated public func selectYRange(from: CGFloat, to: CGFloat) {
        for select in selection.yRange { select(Self.ends(y, from, to)) }
    }

    nonisolated private static func select(_ scale: TepChartScale, _ place: CGFloat, _ selections: [(_TepChartAxisValue?) -> Void]) {
        // Beyond the last category is still the last.
        let place = scale.isCategorical ? min(Double(place), max(scale.start, scale.end)) : Double(place)
        guard let value = scale.value(at: place) else { return }
        for select in selections { select(value) }
    }

    nonisolated private static func ends(_ scale: TepChartScale, _ from: CGFloat, _ to: CGFloat) -> (_TepChartAxisValue, _TepChartAxisValue)? {
        guard let one = scale.value(at: Double(from)), let two = scale.value(at: Double(to)) else { return nil }
        return (one, two)
    }
}

/// What the modifiers around a chart say, from the outside in. Those on the chart itself come after them.
struct ChartEdits {
    var edits: [(inout _TepChartConfiguration) -> Void] = []
    var overlays: [ChartLayer] = []
    var selection = ChartSelection()
    var scrolling = ChartScrolling()
    var labels: [ChartLabel] = []
    var styles = ChartStyles()
}

private struct ChartEditsKey: EnvironmentKey {
    static var defaultValue: ChartEdits { ChartEdits() }
}

extension EnvironmentValues {
    var chartEdits: ChartEdits {
        get { self[ChartEditsKey.self] }
        set { self[ChartEditsKey.self] = newValue }
    }
}

/// A `chartOverlay` or `chartBackground`.
struct ChartLayer {
    var isBehind: Bool
    var alignment: Alignment
    var content: (ChartProxy) -> AnyView
}

public struct Chart<Content: ChartContent>: View {
    package let entries: [_TepChartMarkEntry]
    package var configuration: _TepChartConfiguration
    var own = ChartEdits()
    @Environment(\.chartEdits) private var outer
    /// How far the plot is scrolled, where an overlay has to know.
    @State private var scrolled = CGPoint.zero

    public init(@ChartContentBuilder content: () -> Content) {
        self.entries = content()._tepChartEntries
        self.configuration = _TepChartConfiguration()
    }

    public init<Data: RandomAccessCollection>(
        _ data: Data,
        @ChartContentBuilder content: (Data.Element) -> Content
    ) where Data.Element: Identifiable {
        self.entries = data.flatMap { content($0)._tepChartEntries }
        self.configuration = _TepChartConfiguration()
    }

    public init<Data: RandomAccessCollection, ID: Hashable>(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        @ChartContentBuilder content: (Data.Element) -> Content
    ) {
        _ = id
        self.entries = data.flatMap { content($0)._tepChartEntries }
        self.configuration = _TepChartConfiguration()
    }

    init(entries: [_TepChartMarkEntry], configuration: _TepChartConfiguration) {
        self.entries = entries
        self.configuration = configuration
    }

    public var body: some View {
        var configuration = configuration
        for edit in outer.edits + own.edits { edit(&configuration) }
        let entries = TepChartRenderer.expanded(entries, configuration)
        var labels = ChartLabel.shown(own.labels + outer.labels.reversed())
        if labels.last?.kind == .legend {
            let hasGroups = entries.contains { ($0.foregroundGroup ?? $0.series) != nil }
            if !hasGroups || configuration.showLegend == false { labels.removeLast() }
            configuration.showLegend = false
        }
        let styles = own.styles + outer.styles
        let plain = chart(entries, configuration), shown = configuration
        let chart = styles.isEmpty ? AnyView(plain) : AnyView(StyledChart(chart: AnyView(plain), styles: styles) {
            TepChartRenderer.layout(entries: entries, configuration: shown, size: $0).viewport
        })
        return Group {
            if labels.isEmpty { chart } else { LabeledChart(chart: chart, labels: labels) }
        }
    }

    private func chart(_ entries: [_TepChartMarkEntry], _ configuration: _TepChartConfiguration) -> some View {
        let layers = outer.overlays + own.overlays, selection = outer.selection
        // A pie has no axes to scroll along.
        let scrolls = (configuration.scrollsX || configuration.scrollsY) && !entries.isEmpty && !entries.contains { $0.kind == .sector }
        let canvas = TepChartCanvasView(entries: entries, configuration: configuration)
        return Group {
            if layers.isEmpty, selection.isEmpty, !scrolls {
                canvas
            } else {
                GeometryReader { geometry in
                    let layout = TepChartRenderer.layout(entries: entries, configuration: configuration, size: geometry.size)
                    var proxy = ChartProxy(
                        layout, entries, in: geometry.frame(in: .global), scrolled: scrolls ? scrolled : .zero, select: selection)
                    let _ = proxy.styled = (entries, configuration)
                    ZStack(alignment: .topLeading) {
                        Self.layers(layers.filter(\.isBehind), proxy, geometry.size)
                        if scrolls {
                            TepCore.Canvas { context, size in
                                TepChartRenderer.draw(.fixed, of: layout, entries: entries, configuration: configuration, size: size, into: &context)
                            }
                            .speaking(entries)
                            ChartScrollArea(
                                entries: entries, configuration: configuration, layout: layout, size: geometry.size,
                                scrolling: outer.scrolling, selection: selection,
                                moved: layers.isEmpty ? nil : { place in if place != scrolled { scrolled = place } }
                            )
                        } else {
                            canvas
                            if !selection.isEmpty {
                                ChartSelectionArea(proxy: proxy, selection: selection)
                                    .frame(width: layout.plot.width, height: layout.plot.height)
                                    .padding(.leading, layout.plot.minX).padding(.top, layout.plot.minY)
                            }
                        }
                        Self.layers(layers.filter { !$0.isBehind }, proxy, geometry.size)
                    }
                }
            }
        }
    }

    private static func layers(_ layers: [ChartLayer], _ proxy: ChartProxy, _ size: CGSize) -> some View {
        TepCore.ForEach(Array(layers.enumerated()), id: \.offset) { _, layer in
            layer.content(proxy).frame(width: size.width, height: size.height, alignment: layer.alignment)
        }
    }

    /// Changes this chart, also where a modifier further out says something else.
    private func edited(_ edit: @escaping (inout _TepChartConfiguration) -> Void) -> Chart<Content> {
        var copy = self
        edit(&copy.configuration)
        copy.own.edits.append(edit)
        return copy
    }

    public func chartXAxis(_ visibility: Visibility) -> Chart<Content> {
        edited { $0.showXAxis = visibility != .hidden }
    }

    public func chartYAxis(_ visibility: Visibility) -> Chart<Content> {
        edited { $0.showYAxis = visibility != .hidden }
    }

    public func chartXAxis<A: ChartAxisContent>(@ChartAxisContentBuilder content: () -> A) -> Chart<Content> {
        let axis = TepChartAxis(content()._axisMarks)
        return edited { $0.xAxis = axis }
    }

    public func chartYAxis<A: ChartAxisContent>(@ChartAxisContentBuilder content: () -> A) -> Chart<Content> {
        let axis = TepChartAxis(content()._axisMarks)
        return edited { $0.yAxis = axis }
    }

    public func chartLegend(_ visibility: Visibility) -> Chart<Content> {
        edited { $0.showLegend = visibility == .automatic ? nil : visibility == .visible }
    }

    public func chartLegend(position: AnnotationPosition, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> Chart<Content> {
        edited { 
            $0.showLegend = true
            $0.legendIsBelow = ![.top, .topLeading, .topTrailing].contains(position)
         }
    }

    public func chartXScale<D: ScaleDomain>(domain: D, range: PlotDimensionScaleRange, type: ScaleType? = nil) -> Chart<Content> {
        edited { $0.setScale(.horizontal, domain, range, type) }
    }

    public func chartXScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> Chart<Content> {
        edited { $0.setScale(.horizontal, domain, nil, type) }
    }

    public func chartXScale(range: PlotDimensionScaleRange, type: ScaleType? = nil) -> Chart<Content> {
        edited { $0.setScale(.horizontal, nil, range, type) }
    }

    public func chartXScale(type: ScaleType?) -> Chart<Content> {
        edited { $0.setScale(.horizontal, nil, nil, type) }
    }

    public func chartYScale<D: ScaleDomain>(domain: D, range: PlotDimensionScaleRange, type: ScaleType? = nil) -> Chart<Content> {
        edited { $0.setScale(.vertical, domain, range, type) }
    }

    public func chartYScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> Chart<Content> {
        edited { $0.setScale(.vertical, domain, nil, type) }
    }

    public func chartYScale(range: PlotDimensionScaleRange, type: ScaleType? = nil) -> Chart<Content> {
        edited { $0.setScale(.vertical, nil, range, type) }
    }

    public func chartYScale(type: ScaleType?) -> Chart<Content> {
        edited { $0.setScale(.vertical, nil, nil, type) }
    }

    public func chartForegroundStyleScale<P: Plottable, S: ShapeStyle>(_ mapping: KeyValuePairs<P, S>) -> Chart<Content> {
        let colors = _chartColors(mapping.map { ($0.key, $0.value) })
        return edited { $0.foregroundStyleMapping.merge(colors) { $1 } }
    }

    public func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> Chart<Content> {
        var copy = self
        copy.own.overlays.append(ChartLayer(isBehind: false, alignment: alignment) { AnyView(content($0)) })
        return copy
    }

    public func chartBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> Chart<Content> {
        var copy = self
        copy.own.overlays.append(ChartLayer(isBehind: true, alignment: alignment) { AnyView(content($0)) })
        return copy
    }
}

@resultBuilder
public struct ChartAxisContentBuilder {
    nonisolated public static func buildExpression<A: ChartAxisContent>(_ expression: A) -> AnyChartAxisContent { AnyChartAxisContent(expression) }
    nonisolated public static func buildBlock() -> AnyChartAxisContent { AnyChartAxisContent() }
    nonisolated public static func buildPartialBlock(first: AnyChartAxisContent) -> AnyChartAxisContent { first }
    nonisolated public static func buildPartialBlock(accumulated: AnyChartAxisContent, next: AnyChartAxisContent) -> AnyChartAxisContent {
        AnyChartAxisContent(accumulated, next)
    }
    nonisolated public static func buildOptional(_ component: AnyChartAxisContent?) -> AnyChartAxisContent { component ?? AnyChartAxisContent() }
    nonisolated public static func buildEither(first component: AnyChartAxisContent) -> AnyChartAxisContent { component }
    nonisolated public static func buildEither(second component: AnyChartAxisContent) -> AnyChartAxisContent { component }
    nonisolated public static func buildLimitedAvailability(_ component: AnyChartAxisContent) -> AnyChartAxisContent { component }
}

/// Colors that a chart's marks get by the group that `foregroundStyle(by:)` names.
private func _chartColors<P: Plottable, S: ShapeStyle>(_ pairs: [(P, S)]) -> [String: Color] {
    Dictionary(pairs.compactMap { value, style in
        style._resolvedColorValue.map { (value.tepChartAxisValue.labelText, Color($0)) }
    }) { $1 }
}

/// The modifiers of charts for the charts in any view.
public extension View {
    private func editedCharts(_ edit: @escaping (inout _TepChartConfiguration) -> Void) -> _EnvironmentModifierView<Self> {
        nonisolated(unsafe) let edit = edit
        return transformEnvironment(\.chartEdits) { $0.edits.append(edit) }
    }

    func chartXAxis(_ visibility: Visibility) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.showXAxis = visibility != .hidden }
    }

    func chartYAxis(_ visibility: Visibility) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.showYAxis = visibility != .hidden }
    }

    func chartXAxis<A: ChartAxisContent>(@ChartAxisContentBuilder content: () -> A) -> _EnvironmentModifierView<Self> {
        let axis = TepChartAxis(content()._axisMarks)
        return editedCharts { $0.xAxis = axis }
    }

    func chartYAxis<A: ChartAxisContent>(@ChartAxisContentBuilder content: () -> A) -> _EnvironmentModifierView<Self> {
        let axis = TepChartAxis(content()._axisMarks)
        return editedCharts { $0.yAxis = axis }
    }

    func chartLegend(_ visibility: Visibility) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.showLegend = visibility == .automatic ? nil : visibility == .visible }
    }

    func chartLegend(position: AnnotationPosition, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> _EnvironmentModifierView<Self> {
        editedCharts { 
            $0.showLegend = true
            $0.legendIsBelow = ![.top, .topLeading, .topTrailing].contains(position)
         }
    }

    func chartXScale<D: ScaleDomain>(domain: D, range: PlotDimensionScaleRange, type: ScaleType? = nil) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.horizontal, domain, range, type) }
    }

    func chartXScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.horizontal, domain, nil, type) }
    }

    func chartXScale(range: PlotDimensionScaleRange, type: ScaleType? = nil) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.horizontal, nil, range, type) }
    }

    func chartXScale(type: ScaleType?) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.horizontal, nil, nil, type) }
    }

    func chartYScale<D: ScaleDomain>(domain: D, range: PlotDimensionScaleRange, type: ScaleType? = nil) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.vertical, domain, range, type) }
    }

    func chartYScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.vertical, domain, nil, type) }
    }

    func chartYScale(range: PlotDimensionScaleRange, type: ScaleType? = nil) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.vertical, nil, range, type) }
    }

    func chartYScale(type: ScaleType?) -> _EnvironmentModifierView<Self> {
        editedCharts { $0.setScale(.vertical, nil, nil, type) }
    }

    func chartForegroundStyleScale<P: Plottable, S: ShapeStyle>(_ mapping: KeyValuePairs<P, S>) -> _EnvironmentModifierView<Self> {
        let colors = _chartColors(mapping.map { ($0.key, $0.value) })
        return editedCharts { $0.foregroundStyleMapping.merge(colors) { $1 } }
    }

    func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> _EnvironmentModifierView<Self> {
        nonisolated(unsafe) let layer = ChartLayer(isBehind: false, alignment: alignment) { AnyView(content($0)) }
        return transformEnvironment(\.chartEdits) { $0.overlays.append(layer) }
    }

    func chartBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> _EnvironmentModifierView<Self> {
        nonisolated(unsafe) let layer = ChartLayer(isBehind: true, alignment: alignment) { AnyView(content($0)) }
        return transformEnvironment(\.chartEdits) { $0.overlays.append(layer) }
    }
}
#endif
