import Foundation

#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))
import TepCore

// `LinePlot`, `BarPlot` and the others: marks for a whole collection, or for a function.

/// A property of the elements of a collection, with its name.
public struct PlottableProjection<DataElement, DataValue: Plottable>: @unchecked Sendable {
    let value: (DataElement) -> PlottableValue<DataValue>

    nonisolated func of(_ element: DataElement) -> _TepChartAxisValue { value(element).axisValue }

    nonisolated private init(_ value: @escaping (DataElement) -> PlottableValue<DataValue>) { self.value = value }

    nonisolated public static func value(_ label: Text, _ value: KeyPath<DataElement, DataValue>) -> Self {
        Self { PlottableValue(label.content, $0[keyPath: value]) }
    }

    nonisolated public static func value(_ labelKey: LocalizedStringKey, _ value: KeyPath<DataElement, DataValue>) -> Self {
        .value(Text(labelKey), value)
    }

    @_disfavoredOverload
    nonisolated public static func value(_ label: some StringProtocol, _ value: KeyPath<DataElement, DataValue>) -> Self {
        .value(Text(verbatim: String(label)), value)
    }

    /// The same for all elements.
    nonisolated public static func value(_ label: Text, _ value: DataValue) -> Self {
        nonisolated(unsafe) let value = value
        return Self { _ in PlottableValue(label.content, value) }
    }

    nonisolated public static func value(_ labelKey: LocalizedStringKey, _ value: DataValue) -> Self { .value(Text(labelKey), value) }

    @_disfavoredOverload
    nonisolated public static func value(_ label: some StringProtocol, _ value: DataValue) -> Self { .value(Text(verbatim: String(label)), value) }
}

/// From one value to another.
public extension PlottableProjection where DataValue: Comparable {
    nonisolated static func value(_ label: Text, _ start: KeyPath<DataElement, DataValue>, _ end: KeyPath<DataElement, DataValue>) -> Self {
        Self { PlottableValue(label.content, $0[keyPath: start], to: $0[keyPath: end]) }
    }

    nonisolated static func value(_ labelKey: LocalizedStringKey, _ start: KeyPath<DataElement, DataValue>, _ end: KeyPath<DataElement, DataValue>) -> Self {
        .value(Text(labelKey), start, end)
    }

    @_disfavoredOverload
    nonisolated static func value(_ label: some StringProtocol, _ start: KeyPath<DataElement, DataValue>, _ end: KeyPath<DataElement, DataValue>) -> Self {
        .value(Text(verbatim: String(label)), start, end)
    }
}

/// The whole day, month or other unit of a date.
public extension PlottableProjection where DataValue == Date {
    nonisolated static func value(
        _ label: Text, _ date: KeyPath<DataElement, Date>, unit: Calendar.Component, calendar: Calendar? = nil
    ) -> Self {
        Self { PlottableValue(label.content, $0[keyPath: date], unit: unit) }
    }

    nonisolated static func value(
        _ labelKey: LocalizedStringKey, _ date: KeyPath<DataElement, Date>, unit: Calendar.Component, calendar: Calendar? = nil
    ) -> Self { .value(Text(labelKey), date, unit: unit) }

    @_disfavoredOverload
    nonisolated static func value(
        _ label: some StringProtocol, _ date: KeyPath<DataElement, Date>, unit: Calendar.Component, calendar: Calendar? = nil
    ) -> Self { .value(Text(verbatim: String(label)), date, unit: unit) }
}

/// The width or height of every mark of a plot.
public struct MarkDimensions<DataElement>: ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral, @unchecked Sendable {
    let of: (DataElement) -> MarkDimension
    nonisolated private init(_ of: @escaping (DataElement) -> MarkDimension) { self.of = of }
    nonisolated public init(integerLiteral value: Int) { self.init { _ in .fixed(CGFloat(value)) } }
    nonisolated public init(floatLiteral value: Double) { self.init { _ in .fixed(CGFloat(value)) } }

    nonisolated public static var automatic: Self { Self { _ in .automatic } }
    nonisolated public static func fixed(_ value: CGFloat) -> Self { Self { _ in .fixed(value) } }
    nonisolated public static func ratio(_ value: CGFloat) -> Self { Self { _ in .ratio(value) } }
    nonisolated public static func inset(_ value: CGFloat) -> Self { Self { _ in .inset(value) } }
    nonisolated public static func fixed(_ keyPath: KeyPath<DataElement, CGFloat>) -> Self { Self { .fixed($0[keyPath: keyPath]) } }
    nonisolated public static func ratio(_ keyPath: KeyPath<DataElement, CGFloat>) -> Self { Self { .ratio($0[keyPath: keyPath]) } }
    nonisolated public static func inset(_ keyPath: KeyPath<DataElement, CGFloat>) -> Self { Self { .inset($0[keyPath: keyPath]) } }
}

/// Marks of the elements of a collection, in their order.
public protocol VectorizedChartContent<DataElement>: _PrimitiveChartContent {
    associatedtype DataElement
    nonisolated var _elements: [DataElement] { get }
}

/// The marks of a plot after a modifier.
public struct _ChartPlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated init(_elements: [DataElement], _tepChartEntries: [_TepChartMarkEntry]) {
        (self._elements, self._tepChartEntries) = (_elements, _tepChartEntries)
    }
}

/// For plots that have no data.
public enum _FunctionPlotElement {}

extension VectorizedChartContent {
    nonisolated func changed(_ change: (inout _TepChartMarkEntry, DataElement) -> Void) -> _ChartPlot<DataElement> {
        _ChartPlot(_elements: _elements, _tepChartEntries: zip(_tepChartEntries, _elements).map { entry, element in
            var entry = entry
            change(&entry, element)
            return entry
        })
    }
}

public extension VectorizedChartContent {
    nonisolated func accessibilityLabel(_ label: KeyPath<DataElement, Text>) -> _ChartPlot<DataElement> {
        changed { $0.details.spoken.label = $1[keyPath: label].content }
    }

    @_disfavoredOverload
    nonisolated func accessibilityLabel(_ label: KeyPath<DataElement, some StringProtocol>) -> _ChartPlot<DataElement> {
        changed { $0.details.spoken.label = String($1[keyPath: label]) }
    }

    nonisolated func accessibilityValue(_ valueDescription: KeyPath<DataElement, Text>) -> _ChartPlot<DataElement> {
        changed { $0.details.spoken.value = $1[keyPath: valueDescription].content }
    }

    @_disfavoredOverload
    nonisolated func accessibilityValue(_ value: KeyPath<DataElement, some StringProtocol>) -> _ChartPlot<DataElement> {
        changed { $0.details.spoken.value = String($1[keyPath: value]) }
    }

    nonisolated func accessibilityHidden(_ hidden: KeyPath<DataElement, Bool>) -> _ChartPlot<DataElement> {
        changed { $0.details.spoken.isHidden = $1[keyPath: hidden] }
    }

    nonisolated func foregroundStyle<S: ShapeStyle>(_ keyPath: KeyPath<DataElement, S>) -> _ChartPlot<DataElement> {
        changed { $0.color = $1[keyPath: keyPath]._resolvedColorValue.map { Color($0) } ?? $0.color }
    }

    nonisolated func foregroundStyle<V: Plottable>(by value: PlottableProjection<DataElement, V>) -> _ChartPlot<DataElement> {
        changed { $0.setForeground(value.of($1)) }
    }

    nonisolated func position<V: Plottable>(
        by value: PlottableProjection<DataElement, V>, axis: Axis? = nil, span: MarkDimension = .automatic
    ) -> _ChartPlot<DataElement> {
        changed { $0.positionGroup = value.of($1).labelText }
    }

    nonisolated func opacity(_ keyPath: KeyPath<DataElement, CGFloat>) -> _ChartPlot<DataElement> {
        changed { $0.opacity = Double($1[keyPath: keyPath]) }
    }

    nonisolated func symbol<V: Plottable>(by value: PlottableProjection<DataElement, V>) -> _ChartPlot<DataElement> {
        changed { $0.symbolGroup = value.of($1).labelText }
    }

    nonisolated func symbolSize(_ area: KeyPath<DataElement, CGFloat>) -> _ChartPlot<DataElement> {
        changed { $0.symbolSize = _TepChartMarkEntry.symbolSize(area: Double($1[keyPath: area])) }
    }

    nonisolated func symbolSize<V: Plottable>(by value: PlottableProjection<DataElement, V>) -> _ChartPlot<DataElement> {
        changed { $0.sizeKey = value.of($1) }
    }

    nonisolated func lineStyle(_ style: KeyPath<DataElement, StrokeStyle>) -> _ChartPlot<DataElement> {
        changed { $0.lineStyle = $1[keyPath: style] }
    }

    nonisolated func lineStyle<V: Plottable>(by value: PlottableProjection<DataElement, V>) -> _ChartPlot<DataElement> {
        changed { $0.lineStyleGroup = value.of($1).labelText }
    }
}

extension _TepChartMarkEntry {
    /// The marks of a collection.
    nonisolated static func marks<D: Collection, X: Plottable, Y: Plottable>(
        _ kind: TepChartMarkKind, _ data: D,
        x: PlottableProjection<D.Element, X>? = nil, xStart: PlottableProjection<D.Element, X>? = nil, xEnd: PlottableProjection<D.Element, X>? = nil,
        y: PlottableProjection<D.Element, Y>? = nil, yStart: PlottableProjection<D.Element, Y>? = nil, yEnd: PlottableProjection<D.Element, Y>? = nil,
        _ change: (inout _TepChartMarkEntry, D.Element) -> Void = { _, _ in }
    ) -> [_TepChartMarkEntry] {
        data.map { element in
            var entry = mark(
                kind, x: x?.value(element), xStart: xStart?.value(element), xEnd: xEnd?.value(element),
                y: y?.value(element), yStart: yStart?.value(element), yEnd: yEnd?.value(element))
            change(&entry, element)
            return entry
        }
    }

    nonisolated static func function(_ kind: TepChartMarkKind, _ body: TepChartFunction.Body, _ domain: ClosedRange<Double>?) -> [_TepChartMarkEntry] {
        var entry = _TepChartMarkEntry(kind: kind)
        entry.function = TepChartFunction(body: body, domain: domain)
        if kind == .area { entry.stacking = .unstacked }
        return [entry]
    }
}

public struct LinePlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.line, data, x: x, y: y)
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable, S: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>, series: PlottableProjection<DataElement, S>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.line, data, x: x, y: y) { $0.series = series.of($1).labelText }
    }
}

public extension LinePlot where DataElement == _FunctionPlotElement {
    private nonisolated init(_ body: TepChartFunction.Body, _ domain: ClosedRange<Double>?) {
        _elements = []
        _tepChartEntries = _TepChartMarkEntry.function(.line, body, domain)
    }

    /// The names of the axes are for screen readers, which don't get them yet.
    nonisolated init(
        x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double
    ) { self.init(.line(function), domain) }

    nonisolated init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
        self.init(.line(function), domain)
    }

    @_disfavoredOverload
    nonisolated init(
        x: some StringProtocol, y: some StringProtocol, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double
    ) { self.init(.line(function), domain) }

    nonisolated init(
        x: LocalizedStringKey, y: LocalizedStringKey, t: LocalizedStringKey, domain: ClosedRange<Double>,
        function: @escaping @Sendable (Double) -> (x: Double, y: Double)
    ) { self.init(.curve(function), domain) }

    nonisolated init(x: Text, y: Text, t: Text, domain: ClosedRange<Double>, function: @escaping @Sendable (Double) -> (x: Double, y: Double)) {
        self.init(.curve(function), domain)
    }

    @_disfavoredOverload
    nonisolated init(
        x: some StringProtocol, y: some StringProtocol, t: some StringProtocol, domain: ClosedRange<Double>,
        function: @escaping @Sendable (Double) -> (x: Double, y: Double)
    ) { self.init(.curve(function), domain) }
}

public struct AreaPlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>, stacking: MarkStackingMethod = .standard
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.area, data, x: x, y: y) { entry, _ in entry.stacking = stacking.stacking }
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable, S: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>, series: PlottableProjection<DataElement, S>,
        stacking: MarkStackingMethod = .standard
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.area, data, x: x, y: y) { entry, element in
            entry.stacking = stacking.stacking
            entry.series = series.of(element).labelText
        }
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, yStart: PlottableProjection<DataElement, Y>, yEnd: PlottableProjection<DataElement, Y>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.area, data, x: x, yStart: yStart, yEnd: yEnd)
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable, S: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, yStart: PlottableProjection<DataElement, Y>, yEnd: PlottableProjection<DataElement, Y>,
        series: PlottableProjection<DataElement, S>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.area, data, x: x, yStart: yStart, yEnd: yEnd) {
            $0.series = series.of($1).labelText
        }
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, xStart: PlottableProjection<DataElement, X>, xEnd: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.area, data, xStart: xStart, xEnd: xEnd, y: y)
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable, S: Plottable>(
        _ data: D, xStart: PlottableProjection<DataElement, X>, xEnd: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>,
        series: PlottableProjection<DataElement, S>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.area, data, xStart: xStart, xEnd: xEnd, y: y) { $0.series = series.of($1).labelText }
    }
}

public extension AreaPlot where DataElement == _FunctionPlotElement {
    private nonisolated init(_ body: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double), _ domain: ClosedRange<Double>?) {
        _elements = []
        _tepChartEntries = _TepChartMarkEntry.function(.area, .area(body), domain)
    }

    nonisolated init(
        x: LocalizedStringKey, yStart: LocalizedStringKey, yEnd: LocalizedStringKey, domain: ClosedRange<Double>? = nil,
        function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)
    ) { self.init(function, domain) }

    nonisolated init(
        x: Text, yStart: Text, yEnd: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)
    ) { self.init(function, domain) }

    @_disfavoredOverload
    nonisolated init(
        x: some StringProtocol, yStart: some StringProtocol, yEnd: some StringProtocol, domain: ClosedRange<Double>? = nil,
        function: @escaping @Sendable (Double) -> (yStart: Double, yEnd: Double)
    ) { self.init(function, domain) }

    nonisolated init(
        x: LocalizedStringKey, y: LocalizedStringKey, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double
    ) { self.init({ (0, function($0)) }, domain) }

    nonisolated init(x: Text, y: Text, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double) {
        self.init({ (0, function($0)) }, domain)
    }

    @_disfavoredOverload
    nonisolated init(
        x: some StringProtocol, y: some StringProtocol, domain: ClosedRange<Double>? = nil, function: @escaping @Sendable (Double) -> Double
    ) { self.init({ (0, function($0)) }, domain) }
}

public struct PointPlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.point, data, x: x, y: y)
    }
}

public struct BarPlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>, width: MarkDimensions<DataElement> = .automatic,
        height: MarkDimensions<DataElement> = .automatic, stacking: MarkStackingMethod = .standard
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.bar, data, x: x, y: y) { entry, element in
            let width = width.of(element)
            entry.thickness = (width == .automatic ? height.of(element) : width).thickness
            entry.stacking = stacking.stacking
        }
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, xStart: PlottableProjection<DataElement, X>, xEnd: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>,
        height: MarkDimensions<DataElement> = .automatic
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.bar, data, xStart: xStart, xEnd: xEnd, y: y) { entry, element in
            entry.thickness = height.of(element).thickness
        }
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, yStart: PlottableProjection<DataElement, Y>, yEnd: PlottableProjection<DataElement, Y>,
        width: MarkDimensions<DataElement> = .automatic
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.bar, data, x: x, yStart: yStart, yEnd: yEnd) { entry, element in
            entry.thickness = width.of(element).thickness
        }
    }
}

public struct RectanglePlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>, width: MarkDimensions<DataElement> = .automatic,
        height: MarkDimensions<DataElement> = .automatic
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.rectangle, data, x: x, y: y) { entry, element in
            entry.thickness = width.of(element).thickness
            entry.height = height.of(element).thickness
        }
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, xStart: PlottableProjection<DataElement, X>, xEnd: PlottableProjection<DataElement, X>,
        yStart: PlottableProjection<DataElement, Y>, yEnd: PlottableProjection<DataElement, Y>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(
            .rectangle, data, xStart: xStart, xEnd: xEnd, yStart: yStart, yEnd: yEnd)
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, yStart: PlottableProjection<DataElement, Y>, yEnd: PlottableProjection<DataElement, Y>,
        width: MarkDimensions<DataElement> = .automatic
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.rectangle, data, x: x, yStart: yStart, yEnd: yEnd) { $0.thickness = width.of($1).thickness }
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, xStart: PlottableProjection<DataElement, X>, xEnd: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>,
        height: MarkDimensions<DataElement> = .automatic
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.rectangle, data, xStart: xStart, xEnd: xEnd, y: y) { $0.height = height.of($1).thickness }
    }
}

public struct RulePlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<D: RandomAccessCollection, X: Plottable>(_ data: D, x: PlottableProjection<DataElement, X>) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.rule, data, x: x, y: PlottableProjection<DataElement, Double>?.none)
    }

    nonisolated public init<D: RandomAccessCollection, Y: Plottable>(_ data: D, y: PlottableProjection<DataElement, Y>) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.rule, data, x: PlottableProjection<DataElement, Double>?.none, y: y)
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, xStart: PlottableProjection<DataElement, X>, xEnd: PlottableProjection<DataElement, X>, y: PlottableProjection<DataElement, Y>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.rule, data, xStart: xStart, xEnd: xEnd, y: y)
    }

    nonisolated public init<D: RandomAccessCollection, X: Plottable, Y: Plottable>(
        _ data: D, x: PlottableProjection<DataElement, X>, yStart: PlottableProjection<DataElement, Y>, yEnd: PlottableProjection<DataElement, Y>
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.rule, data, x: x, yStart: yStart, yEnd: yEnd)
    }
}

public struct SectorPlot<DataElement>: VectorizedChartContent {
    nonisolated(unsafe) public let _elements: [DataElement]
    public let _tepChartEntries: [_TepChartMarkEntry]

    nonisolated public init<D: RandomAccessCollection, A: Plottable>(
        _ data: D, angle: PlottableProjection<DataElement, A>, innerRadius: MarkDimension = .automatic, outerRadius: MarkDimension = .automatic,
        angularInset: CGFloat? = nil
    ) where D.Element == DataElement {
        _elements = Array(data)
        _tepChartEntries = _TepChartMarkEntry.marks(.sector, data, x: PlottableProjection<DataElement, Double>?.none, y: PlottableProjection<DataElement, Double>?.none) { entry, element in
            let angle = angle.value(element)
            (entry.angle, entry.yLabel) = (angle.axisValue.numericValue ?? 0, angle.label)
            (entry.thickness, entry.height) = (innerRadius.thickness, outerRadius.thickness)
            entry.angularInset = Double(angularInset ?? 0)
        }
    }
}
#endif
