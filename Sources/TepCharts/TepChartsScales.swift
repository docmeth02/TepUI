import Foundation
import TepCore

// How values become places, colors, sizes, shapes and line styles.

/// Whether equal steps of a value are equal distances.
public struct ScaleType: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case linear, log, power(Double), symmetricLog(Double) }
    let kind: Kind

    public static var linear: ScaleType { ScaleType(kind: .linear) }
    /// Equal distances multiply the value. Only for values above zero.
    public static var log: ScaleType { ScaleType(kind: .log) }
    /// Dates and categories are known by their values.
    public static var date: ScaleType { .linear }
    public static var category: ScaleType { .linear }
    public static func power(exponent: Double) -> ScaleType { ScaleType(kind: .power(exponent)) }
    public static var squareRoot: ScaleType { .power(exponent: 0.5) }
    /// Like `log` far from zero, and through zero in a straight line.
    public static func symmetricLog(slopeAtZero: Double) -> ScaleType { ScaleType(kind: .symmetricLog(slopeAtZero)) }
    public static var symmetricLog: ScaleType { .symmetricLog(slopeAtZero: 1) }

    func bent(_ value: Double) -> Double {
        switch kind {
        case .linear: value
        case .log: log10(value)
        case .power(let exponent): value < 0 ? -pow(-value, exponent) : pow(value, exponent)
        case .symmetricLog(let slope): (value < 0 ? -1 : 1) * log1p(slope * abs(value))
        }
    }

    func straight(_ value: Double) -> Double {
        switch kind {
        case .linear: value
        case .log: pow(10, value)
        case .power(let exponent): value < 0 ? -pow(-value, 1 / exponent) : pow(value, 1 / exponent)
        case .symmetricLog(let slope): (value < 0 ? -1 : 1) * expm1(abs(value)) / slope
        }
    }
}

/// What an app says about an axis besides its values.
package struct TepChartAxisScale: Equatable, Sendable {
    var type = ScaleType.linear
    var isReversed = false
    /// Room at the ends of the plot, in points.
    var startPadding = 0.0
    var endPadding = 0.0
    /// Changes the values that the axis would go from and to by itself, or its categories.
    var edit: TepChartDomainEdit?
    nonisolated package init() {}
}

/// Something that an app computes. Two are never known to be the same.
struct TepChartDomainEdit: Equatable, @unchecked Sendable {
    let values: ([_TepChartAxisValue]) -> [_TepChartAxisValue]
    static func == (one: Self, other: Self) -> Bool { false }
}

/// What the names and numbers of colors, shapes, sizes or line styles go from and to.
struct TepChartDomain: Equatable, Sendable {
    /// In this order, also those that no mark has.
    var names: [String] = []
    var numbers: ClosedRange<Double>?
    var isReversed = false
    var includesZero = true
    var type = ScaleType.linear

    /// The names in their order, of which marks have `seen`. As on macOS, one that isn't in the domain has the usual look.
    func all(_ seen: [String]) -> [String] { names.isEmpty || seen.isEmpty ? seen : names }

    /// How far `number` is on the way from the least to the greatest, 0 to 1.
    func part(_ number: Double, of seen: ClosedRange<Double>, isDate: Bool = false) -> Double {
        let numbers = numbers ?? (isDate || !includesZero || type == .log ? seen : min(0, seen.lowerBound)...max(0, seen.upperBound))
        let low = type.bent(numbers.lowerBound), length = type.bent(numbers.upperBound) - low
        guard length > 0, length.isFinite else { return 1 }
        let part = min(max((type.bent(number) - low) / length, 0), 1)
        return isReversed ? 1 - part : part
    }
}

/// Colors, shapes, sizes and line styles for what `foregroundStyle(by:)` and the others name.
package struct TepChartStyles: Equatable, Sendable {
    /// Something that an app computes. Two are never known to be the same.
    struct Map<Value>: Equatable, @unchecked Sendable {
        let value: (_TepChartAxisValue) -> Value?
        static func == (one: Self, other: Self) -> Bool { false }
    }
    var colors: [TepCore.Color] = []
    /// Whether numbers have colors between `colors`, and not one of them.
    var isGradient = false
    var colorDomain = TepChartDomain()
    var symbolDomain = TepChartDomain()
    var sizeDomain = TepChartDomain()
    var lineDomain = TepChartDomain()
    var color: Map<TepCore.Color>?
    var symbols: [TepChartShape] = []
    var symbolOf: [String: TepChartShape] = [:]
    var symbolFor: Map<TepChartShape>?
    /// Areas of the symbols for the least and the largest number.
    var sizes: ClosedRange<Double> = 0...1200
    var size: Map<Double>?
    var lines: [TepCore.StrokeStyle] = []
    var lineOf: [String: TepCore.StrokeStyle] = [:]
    var lineFor: Map<TepCore.StrokeStyle>?
    nonisolated package init() {}

    static let usualSymbols = ["circle", "square", "triangle", "diamond", "pentagon", "plus", "cross", "asterisk"].map { TepChartShape($0) }
    static let usualLines: [TepCore.StrokeStyle] = [[], [6, 4], [2, 3], [8, 3, 2, 3], [12, 4], [4, 2]].map { TepCore.StrokeStyle(lineWidth: 2, dash: $0) }
    /// From a light to the full color of the first group.
    static let usualColors = [TepCore.Color(red: 0.85, green: 0.93, blue: 1), TepCore.Color(red: 0.05, green: 0.48, blue: 0.98)]

    /// The color of `part`, 0 to 1, of the way through the colors.
    func color(at part: Double) -> TepCore.Color {
        let colors = colors.isEmpty ? Self.usualColors : colors
        let part = min(max(part, 0), 1)
        guard isGradient || self.colors.isEmpty, colors.count > 1 else { return colors[min(Int(part * Double(colors.count)), colors.count - 1)] }
        let place = part * Double(colors.count - 1), index = min(Int(place), colors.count - 2), rest = place - Double(index)
        let one = colors[index]._resolvedColorValue ?? .accentColor, two = colors[index + 1]._resolvedColorValue ?? .accentColor
        func between(_ one: Double, _ two: Double) -> Double { one + (two - one) * rest }
        return TepCore.Color(
            red: between(one.red, two.red), green: between(one.green, two.green), blue: between(one.blue, two.blue),
            opacity: between(one.opacity, two.opacity))
    }

    /// Gives every mark the shape, size and line style that its value has.
    func applied(to entries: [_TepChartMarkEntry]) -> [_TepChartMarkEntry] {
        guard entries.contains(where: { $0.symbolGroup != nil || $0.sizeKey != nil || $0.lineStyleGroup != nil }) else { return entries }
        let looks = TepChartLooks(self, entries)
        return entries.map { entry in
            var entry = entry
            if let group = entry.symbolGroup { entry.symbol = looks.symbol(group) }
            if let group = entry.lineStyleGroup { entry.lineStyle = looks.line(group) }
            if let key = entry.sizeKey { entry.symbolSize = _TepChartMarkEntry.symbolSize(area: looks.area(key)) }
            return entry
        }
    }
}

/// The shape, size and line style of every value in a chart.
struct TepChartLooks {
    let styles: TepChartStyles
    let symbols: [String]
    let lines: [String]
    /// What has a size and isn't a number.
    let sizes: [String]
    /// The least and the greatest number with a size.
    let numbers: ClosedRange<Double>?

    init(_ styles: TepChartStyles, _ entries: [_TepChartMarkEntry]) {
        func names(_ name: (_TepChartMarkEntry) -> String?) -> [String] {
            var seen = Set<String>()
            return entries.compactMap(name).filter { seen.insert($0).inserted }
        }
        self.styles = styles
        symbols = styles.symbolDomain.all(names(\.symbolGroup))
        lines = styles.lineDomain.all(names(\.lineStyleGroup))
        sizes = styles.sizeDomain.all(names { $0.sizeKey.flatMap { $0.numericValue == nil ? $0.labelText : nil } })
        let found = entries.compactMap(\.sizeKey?.numericValue)
        numbers = found.min().map { $0...found.max()! }
    }

    func symbol(_ group: String) -> TepChartShape? {
        let usual = styles.symbols.isEmpty ? TepChartStyles.usualSymbols : styles.symbols
        return styles.symbolFor?.value(.categorical(group)) ?? styles.symbolOf[group] ?? symbols.firstIndex(of: group).map { usual[$0 % usual.count] }
    }

    func line(_ group: String) -> TepCore.StrokeStyle? {
        let usual = styles.lines.isEmpty ? TepChartStyles.usualLines : styles.lines
        return styles.lineFor?.value(.categorical(group)) ?? styles.lineOf[group] ?? lines.firstIndex(of: group).map { usual[$0 % usual.count] }
    }

    func area(_ key: _TepChartAxisValue) -> Double {
        if let size = styles.size?.value(key) { return size }
        let part = key.numericValue.map { styles.sizeDomain.part($0, of: numbers ?? $0...$0) }
            ?? Double((sizes.firstIndex(of: key.labelText) ?? 0) + 1) / Double(max(1, sizes.count))
        return max(styles.sizes.lowerBound, part * styles.sizes.upperBound)
    }
}

extension _TepChartMarkEntry {
    nonisolated static func symbolSize(area: Double) -> Double { max(2, area > 1 ? area.squareRoot() : 1) }

    nonisolated mutating func setForeground(_ value: _TepChartAxisValue) {
        foregroundGroup = value.labelText
        foregroundKey = value
    }
}

#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))

/// What an axis or another scale goes from and to.
public protocol ScaleDomain {
    func _apply(_ axis: Axis, _ configuration: inout _TepChartConfiguration)
}

private func setDomain(
    _ axis: Axis, _ configuration: inout _TepChartConfiguration, _ range: ClosedRange<Double>?, _ categories: [String]?, isReversed: Bool
) {
    if axis == .horizontal {
        if let range { configuration.xDomain = range }
        if let categories { configuration.xCategories = categories }
        configuration.xScale.isReversed = isReversed
    } else {
        if let range { configuration.yDomain = range }
        if let categories { configuration.yCategories = categories }
        configuration.yScale.isReversed = isReversed
    }
}

extension ClosedRange: ScaleDomain where Bound: Plottable {
    public func _apply(_ axis: Axis, _ configuration: inout _TepChartConfiguration) {
        guard let low = lowerBound.tepChartAxisValue.numericValue, let high = upperBound.tepChartAxisValue.numericValue else { return }
        setDomain(axis, &configuration, low...Swift.max(low, high), nil, isReversed: false)
    }
}

extension Array: ScaleDomain where Element: Plottable {
    /// Categories in this order, or numbers of which the first is at the start.
    public func _apply(_ axis: Axis, _ configuration: inout _TepChartConfiguration) {
        let numbers = compactMap(\.tepChartAxisValue.numericValue)
        if let low = numbers.min(), let high = numbers.max() {
            setDomain(axis, &configuration, low...high, nil, isReversed: numbers[0] > numbers[numbers.count - 1])
        } else {
            setDomain(axis, &configuration, nil, map(\.tepChartAxisValue.labelText), isReversed: false)
        }
    }
}

/// The range of an axis that follows from the values.
public struct AutomaticScaleDomain: ScaleDomain, Sendable {
    var includesZero = true
    var isReversed = false
    var edit: TepChartDomainEdit?

    public func _apply(_ axis: Axis, _ configuration: inout _TepChartConfiguration) {
        if axis == .horizontal { configuration.xScale.edit = edit } else { configuration.yScale.edit = edit }
        if axis == .horizontal { configuration.xIncludesZero = includesZero } else { configuration.yIncludesZero = includesZero }
        setDomain(axis, &configuration, nil, nil, isReversed: isReversed)
    }
}

public extension ScaleDomain where Self == AutomaticScaleDomain {
    static var automatic: AutomaticScaleDomain { AutomaticScaleDomain() }
    static func automatic(includesZero: Bool? = nil, reversed: Bool? = nil) -> AutomaticScaleDomain {
        AutomaticScaleDomain(includesZero: includesZero ?? true, isReversed: reversed ?? false)
    }

    /// `modifyInferredDomain` gets the categories, or the least and the greatest value, and changes them.
    static func automatic<DataValue: Plottable>(
        includesZero: Bool? = nil, reversed: Bool? = nil, dataType: DataValue.Type, modifyInferredDomain: @escaping (inout [DataValue]) -> Void
    ) -> AutomaticScaleDomain {
        var domain = automatic(includesZero: includesZero, reversed: reversed)
        domain.edit = TepChartDomainEdit { found in
            var values = found.compactMap { DataValue.at($0) }
            modifyInferredDomain(&values)
            return values.map(\.tepChartAxisValue)
        }
        return domain
    }
}

extension ScaleDomain {
    /// The same for something that isn't an axis.
    func domain(_ type: ScaleType?) -> TepChartDomain {
        var axis = _TepChartConfiguration()
        _apply(.horizontal, &axis)
        return TepChartDomain(
            names: axis.xCategories ?? [], numbers: axis.xDomain, isReversed: axis.xScale.isReversed, includesZero: axis.xIncludesZero, type: type ?? .linear)
    }
}

extension ArraySlice: ScaleDomain where Element: Plottable {
    public func _apply(_ axis: Axis, _ configuration: inout _TepChartConfiguration) { Array(self)._apply(axis, &configuration) }
}

/// The colors or sizes that a scale chooses from.
public protocol ScaleRange {
    associatedtype VisualValue
    var _values: [VisualValue] { get }
    /// Whether numbers also have what lies between two of them.
    var _isContinuous: Bool { get }
}

extension Array: ScaleRange {
    public var _values: [Element] { self }
    public var _isContinuous: Bool { false }
}

extension ArraySlice: ScaleRange {
    public var _values: [Element] { Array(self) }
    public var _isContinuous: Bool { false }
}

extension ClosedRange: ScaleRange where Bound: BinaryFloatingPoint {
    public var _values: [Bound] { [lowerBound, upperBound] }
    public var _isContinuous: Bool { true }
}

extension Gradient: ScaleRange {
    public var _values: [Color] { stops.map(\.color) }
    public var _isContinuous: Bool { true }
}

/// The part of the plot that an axis uses.
public struct PlotDimensionScaleRange: Sendable {
    let start: Double
    let end: Double
    public static var plotDimension: Self { Self(start: 0, end: 0) }
    public static func plotDimension(padding: CGFloat) -> Self { Self(start: Double(padding), end: Double(padding)) }
    public static func plotDimension(startPadding: CGFloat = 0, endPadding: CGFloat = 0) -> Self {
        Self(start: Double(startPadding), end: Double(endPadding))
    }
}

extension _TepChartConfiguration {
    mutating func setScale(_ axis: Axis, _ domain: (any ScaleDomain)?, _ range: PlotDimensionScaleRange?, _ type: ScaleType?) {
        domain?._apply(axis, &self)
        let path = axis == .horizontal ? \_TepChartConfiguration.xScale : \.yScale
        if let range { (self[keyPath: path].startPadding, self[keyPath: path].endPadding) = (range.start, range.end) }
        if let type { self[keyPath: path].type = type }
    }
}

public extension ChartContent {
    nonisolated func symbolSize(_ size: CGSize) -> AnyChartContent { symbolSize(size.width * size.height) }

    nonisolated func symbolSize<V: Plottable>(by value: PlottableValue<V>) -> AnyChartContent {
        let key = value.axisValue
        return AnyChartContent(_tepChartEntries.map { entry in
            var entry = entry
            entry.sizeKey = key
            return entry
        })
    }

    nonisolated func lineStyle<V: Plottable>(by value: PlottableValue<V>) -> AnyChartContent {
        let group = value.axisValue.labelText
        return AnyChartContent(_tepChartEntries.map { entry in
            var entry = entry
            entry.lineStyleGroup = group
            return entry
        })
    }
}

private func _colors<R: ScaleRange>(_ range: R) -> [Color] where R.VisualValue: ShapeStyle {
    range._values.compactMap { $0._resolvedColorValue.map { Color($0) } }
}

private func names<K: Plottable, V>(_ pairs: [(K, V)]) -> [String: V] { Dictionary(pairs.map { ($0.tepChartAxisValue.labelText, $1) }) { $1 } }

public extension View {
    private func styled(_ edit: @escaping (inout TepChartStyles) -> Void) -> some View {
        nonisolated(unsafe) let edit = edit
        return transformEnvironment(\.chartEdits) { $0.edits.append { edit(&$0.styles) } }
    }

    private func colored(_ domain: TepChartDomain?, _ colors: [Color]? = nil, isGradient: Bool = false, type: ScaleType? = nil) -> some View {
        styled {
            if let domain { $0.colorDomain = domain }
            if let colors { ($0.colors, $0.isGradient) = (colors, isGradient) }
            if let type { $0.colorDomain.type = type }
        }
    }

    /// Colors in turn for names. Numbers get one of them each, by how large they are, or one between those of a gradient.
    func chartForegroundStyleScale<R: ScaleRange>(range: R, type: ScaleType? = nil) -> some View where R.VisualValue: ShapeStyle {
        colored(nil, _colors(range), isGradient: range._isContinuous, type: type)
    }

    func chartForegroundStyleScale<D: ScaleDomain, R: ScaleRange>(domain: D, range: R, type: ScaleType? = nil) -> some View where R.VisualValue: ShapeStyle {
        colored(domain.domain(type), _colors(range), isGradient: range._isContinuous)
    }

    func chartForegroundStyleScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> some View { colored(domain.domain(type)) }
    func chartForegroundStyleScale(type: ScaleType? = nil) -> some View { colored(nil, type: type) }

    func chartForegroundStyleScale<D: Collection, S: ShapeStyle>(domain: D, mapping: @escaping (D.Element) -> S) -> some View where D.Element: Plottable {
        let colors = names(domain.map { ($0, mapping($0)) }).compactMapValues { $0._resolvedColorValue.map { Color($0) } }
        let order = Array(domain).domain(nil)
        return styled { ($0.color, $0.colorDomain) = (TepChartStyles.Map { colors[$0.labelText] }, order) }
    }

    func chartForegroundStyleScale<V: Plottable, S: ShapeStyle>(mapping: @escaping (V) -> S) -> some View {
        styled { $0.color = TepChartStyles.Map { $0.converted(to: V.self).flatMap { mapping($0)._resolvedColorValue }.map { Color($0) } } }
    }

    func chartSymbolScale<S: ChartSymbolShape>(range: [S]) -> some View { chartSymbolScale(range: range as [any ChartSymbolShape]) }

    @_disfavoredOverload
    func chartSymbolScale(range: [any ChartSymbolShape]) -> some View {
        let shapes = range.map { TepChartShape(of: $0) }
        return styled { $0.symbols = shapes }
    }

    func chartSymbolScale<V: Plottable, S: ChartSymbolShape>(domain: [V], range: [S]) -> some View {
        chartSymbolScale(domain: domain, range: range as [any ChartSymbolShape])
    }

    @_disfavoredOverload
    func chartSymbolScale<V: Plottable>(domain: [V], range: [any ChartSymbolShape]) -> some View {
        let shapes = range.map { TepChartShape(of: $0) }
        return styled { ($0.symbolDomain, $0.symbols) = (domain.domain(nil), shapes) }
    }

    func chartSymbolScale<D: ScaleDomain>(domain: D) -> some View { styled { $0.symbolDomain = domain.domain(nil) } }

    func chartSymbolScale<D: Collection, S: ChartSymbolShape>(domain: D, mapping: @escaping (D.Element) -> S) -> some View where D.Element: Plottable {
        chartSymbolScale(domain: Array(domain), range: domain.map { mapping($0) as any ChartSymbolShape })
    }

    func chartSymbolScale<V: Plottable, S: ChartSymbolShape>(mapping: @escaping (V) -> S) -> some View {
        styled { $0.symbolFor = TepChartStyles.Map { $0.converted(to: V.self).map { TepChartShape(of: mapping($0)) } } }
    }

    func chartSymbolScale<V: Plottable, S: ChartSymbolShape>(_ mapping: KeyValuePairs<V, S>) -> some View {
        let shapes = names(mapping.map { ($0.key, TepChartShape(of: $0.value)) })
        return styled { $0.symbolOf = shapes }
    }

    private func sized(_ domain: TepChartDomain?, _ areas: [CGFloat]? = nil, type: ScaleType? = nil) -> some View {
        styled {
            if let domain { $0.sizeDomain = domain }
            if let low = areas?.min(), let high = areas?.max() { $0.sizes = Double(low)...Double(high) }
            if let type { $0.sizeDomain.type = type }
        }
    }

    /// Areas for the numbers of `symbolSize(by:)`, from zero to the largest.
    func chartSymbolSizeScale<R: ScaleRange>(range: R, type: ScaleType? = nil) -> some View where R.VisualValue == CGFloat {
        sized(nil, range._values, type: type)
    }

    func chartSymbolSizeScale<D: ScaleDomain, R: ScaleRange>(domain: D, range: R, type: ScaleType? = nil) -> some View where R.VisualValue == CGFloat {
        sized(domain.domain(type), range._values)
    }

    func chartSymbolSizeScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> some View { sized(domain.domain(type)) }
    func chartSymbolSizeScale(type: ScaleType? = nil) -> some View { sized(nil, type: type) }

    func chartSymbolSizeScale<D: Collection>(domain: D, mapping: @escaping (D.Element) -> CGFloat) -> some View where D.Element: Plottable {
        let sizes = names(domain.map { ($0, Double(mapping($0))) }), order = Array(domain).domain(nil)
        return styled { ($0.size, $0.sizeDomain) = (TepChartStyles.Map { sizes[$0.labelText] }, order) }
    }

    func chartSymbolSizeScale<V: Plottable>(_ mapping: KeyValuePairs<V, CGFloat>) -> some View {
        let sizes = names(mapping.map { ($0.key, Double($0.value)) })
        return styled { $0.size = TepChartStyles.Map { sizes[$0.labelText] } }
    }

    func chartSymbolSizeScale<V: Plottable>(mapping: @escaping (V) -> CGFloat) -> some View {
        styled { $0.size = TepChartStyles.Map { $0.converted(to: V.self).map { Double(mapping($0)) } } }
    }

    func chartLineStyleScale(range: [StrokeStyle]) -> some View { styled { $0.lines = range } }

    func chartLineStyleScale<V: Plottable>(domain: [V], range: [StrokeStyle]) -> some View {
        styled { ($0.lineDomain, $0.lines) = (domain.domain(nil), range) }
    }

    func chartLineStyleScale<D: ScaleDomain>(domain: D) -> some View { styled { $0.lineDomain = domain.domain(nil) } }

    func chartLineStyleScale<D: Collection>(domain: D, mapping: @escaping (D.Element) -> StrokeStyle) -> some View where D.Element: Plottable {
        chartLineStyleScale(domain: Array(domain), range: domain.map(mapping))
    }

    func chartLineStyleScale<V: Plottable>(mapping: @escaping (V) -> StrokeStyle) -> some View {
        styled { $0.lineFor = TepChartStyles.Map { $0.converted(to: V.self).map(mapping) } }
    }

    func chartLineStyleScale<V: Plottable>(_ mapping: KeyValuePairs<V, StrokeStyle>) -> some View {
        let lines = names(mapping.map { ($0.key, $0.value) })
        return styled { $0.lineOf = lines }
    }
}
#endif
