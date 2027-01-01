import Foundation
import TepCore

// Pure-Swift Canvas-backed charting engine shared across all platforms (Apple, Android, Windows, Linux).
// Renders BarMark, LineMark, AreaMark, PointMark, RuleMark, and SectorMark directly into
// `TepCore.GraphicsContext` vector draw commands, which execute natively on Compose Canvas,
// WinUI 3 Canvas, and GTK4 Cairo.

public enum _TepChartAxisValue: Equatable, Hashable, Sendable {
    case numeric(Double)
    case categorical(String)
    case date(Date)

    package var numericValue: Double? {
        switch self {
        case .numeric(let v): return v
        case .date(let d): return d.timeIntervalSince1970
        case .categorical: return nil
        }
    }

    package var labelText: String {
        switch self {
        case .numeric(let v):
            if v.rounded() == v, abs(v) < 1_000_000 {
                return String(Int(v))
            }
            return String(format: "%.1f", v)
        case .categorical(let s):
            return s
        case .date(let d):
            let f = DateFormatter()
            f.dateStyle = .short
            f.timeStyle = .none
            return f.string(from: d)
        }
    }
}

package enum TepChartMarkKind: String, Equatable, Hashable, Sendable {
    case bar
    case line
    case area
    case point
    case rule
    case sector
    case rectangle
}

/// How a line gets from one point to the next. `InterpolationMethod` off Apple.
public struct _TepChartInterpolationMethod: Equatable, Sendable {
    enum Way: Equatable, Sendable { case linear, monotone, stepStart, stepCenter, stepEnd, cardinal(tension: Double), catmullRom(alpha: Double) }
    let way: Way

    nonisolated public static var linear: Self { Self(way: .linear) }
    nonisolated public static var monotone: Self { Self(way: .monotone) }
    nonisolated public static var stepStart: Self { Self(way: .stepStart) }
    nonisolated public static var stepCenter: Self { Self(way: .stepCenter) }
    nonisolated public static var stepEnd: Self { Self(way: .stepEnd) }
    nonisolated public static var cardinal: Self { cardinal(tension: 0) }
    nonisolated public static func cardinal(tension: CGFloat) -> Self { Self(way: .cardinal(tension: Double(tension))) }
    nonisolated public static var catmullRom: Self { catmullRom(alpha: 0.5) }
    nonisolated public static func catmullRom(alpha: CGFloat) -> Self { Self(way: .catmullRom(alpha: Double(alpha))) }
}

public struct _TepChartMarkEntry: Equatable, Sendable {
    package var kind: TepChartMarkKind
    package var xLabel: String?
    package var x: _TepChartAxisValue?
    package var xEnd: _TepChartAxisValue?
    package var yLabel: String?
    package var y: _TepChartAxisValue?
    package var yStart: _TepChartAxisValue?
    package var yEnd: _TepChartAxisValue?
    package var angle: Double?
    package var innerRadiusRatio: Double
    package var outerRadiusRatio: Double
    package var angularInset: Double
    package var series: String?
    package var foregroundGroup: String?
    package var color: TepCore.Color?
    package var lineWidth: Double
    package var dash: [CGFloat]
    package var symbolSize: Double
    package var cornerRadius: Double
    package var opacity: Double
    package var interpolation: _TepChartInterpolationMethod
    package var annotationText: String?

    enum Thickness: Equatable, Sendable { case automatic, fixed(Double), ratio(Double), inset(Double) }
    var xStart: _TepChartAxisValue?
    var xUnit: Calendar.Component?
    var yUnit: Calendar.Component?
    /// The range that `x` or `y` is the middle of.
    var xSpan: ClosedRange<Double>?
    var ySpan: ClosedRange<Double>?
    /// The width of a bar across its length, and the size of a rectangle.
    var thickness = Thickness.automatic
    var height = Thickness.automatic
    var stacking = Stacking.standard
    /// Bars of different groups are side by side.
    var positionGroup: String?
    var symbol: TepChartShape?
    /// By which value the symbols differ.
    var symbolGroup: String?
    var annotations: [TepChartAnnotation] = []
    var details = TepChartMarkDetails()
    var lineStyle: TepCore.StrokeStyle?
    var hasLineStyle: Bool { lineStyle != nil || !dash.isEmpty || lineWidth != 2 }
    var hasCornerRadius = false
    /// What `foregroundStyle(by:)`, `symbolSize(by:)` and `lineStyle(by:)` were given.
    var foregroundKey: _TepChartAxisValue?
    var sizeKey: _TepChartAxisValue?
    var lineStyleGroup: String?
    /// The plot of a function, until it is laid out. Then it is many entries.
    var function: TepChartFunction?
    var isSampled = false
    /// Lines are drawn through the entries of one part.
    var part: String?
    var keepsOrder = false
    /// What an axis has to show of the values.
    var yLimit: ClosedRange<Double>?
    var stroke: TepCore.StrokeStyle { lineStyle ?? TepCore.StrokeStyle(lineWidth: max(1, lineWidth), dash: dash) }

    enum Stacking: Equatable, Sendable { case standard, unstacked, normalized, center }

    nonisolated package init(
        kind: TepChartMarkKind,
        xLabel: String? = nil,
        x: _TepChartAxisValue? = nil,
        xEnd: _TepChartAxisValue? = nil,
        yLabel: String? = nil,
        y: _TepChartAxisValue? = nil,
        yStart: _TepChartAxisValue? = nil,
        yEnd: _TepChartAxisValue? = nil,
        angle: Double? = nil,
        innerRadiusRatio: Double = 0,
        outerRadiusRatio: Double = 1,
        angularInset: Double = 0,
        series: String? = nil,
        foregroundGroup: String? = nil,
        color: TepCore.Color? = nil,
        lineWidth: Double = 2.0,
        dash: [CGFloat] = [],
        symbolSize: Double = 6.0,
        cornerRadius: Double = 3.0,
        opacity: Double = 1.0,
        interpolation: _TepChartInterpolationMethod = .linear,
        annotationText: String? = nil
    ) {
        self.kind = kind
        self.xLabel = xLabel
        self.x = x
        self.xEnd = xEnd
        self.yLabel = yLabel
        self.y = y
        self.yStart = yStart
        self.yEnd = yEnd
        self.angle = angle
        self.innerRadiusRatio = innerRadiusRatio
        self.outerRadiusRatio = outerRadiusRatio
        self.angularInset = angularInset
        self.series = series
        self.foregroundGroup = foregroundGroup
        self.color = color
        self.lineWidth = lineWidth
        self.dash = dash
        self.symbolSize = symbolSize
        self.cornerRadius = cornerRadius
        self.opacity = opacity
        self.interpolation = interpolation
        self.annotationText = annotationText
    }
}

public struct _TepChartConfiguration: Equatable, Sendable {
    package var showXAxis: Bool = true
    package var showYAxis: Bool = true
    package var showLegend: Bool? = nil
    package var xDomain: ClosedRange<Double>? = nil
    package var yDomain: ClosedRange<Double>? = nil
    package var xAxisLabel: String? = nil
    package var yAxisLabel: String? = nil
    package var foregroundStyleMapping: [String: TepCore.Color] = [:]
    /// The marks of the axes, or nil for the usual ones.
    package var xAxis: TepChartAxis? = nil
    package var yAxis: TepChartAxis? = nil
    /// The categories of an axis, in the order of the app.
    package var xCategories: [String]? = nil
    package var yCategories: [String]? = nil
    package var legendIsBelow = true
    /// Axes of numbers begin at zero, unless the app says otherwise.
    package var xIncludesZero = true
    package var yIncludesZero = true
    /// The axes along which the plot is longer than the chart, and how much of them shows. Nil is a third.
    var scrollsX = false
    var scrollsY = false
    var xVisible: Double?
    var yVisible: Double?
    var xScale = TepChartAxisScale()
    var yScale = TepChartAxisScale()
    var styles = TepChartStyles()

    nonisolated package init() {}
}

package enum TepChartRenderer {
    package static let defaultPalette: [TepCore.Color] = [
        TepCore.Color(red: 0.05, green: 0.48, blue: 0.98), // Blue
        TepCore.Color(red: 0.19, green: 0.72, blue: 0.36), // Green
        TepCore.Color(red: 0.96, green: 0.52, blue: 0.12), // Orange
        TepCore.Color(red: 0.62, green: 0.32, blue: 0.88), // Purple
        TepCore.Color(red: 0.90, green: 0.24, blue: 0.32), // Red
        TepCore.Color(red: 0.14, green: 0.72, blue: 0.74), // Teal
        TepCore.Color(red: 0.95, green: 0.74, blue: 0.12), // Yellow
        TepCore.Color(red: 0.88, green: 0.32, blue: 0.62), // Pink
        TepCore.Color(red: 0.34, green: 0.40, blue: 0.86), // Indigo
        TepCore.Color(red: 0.52, green: 0.60, blue: 0.66), // Slate
    ]

    @MainActor
    package static func render(
        entries: [_TepChartMarkEntry],
        configuration: _TepChartConfiguration = _TepChartConfiguration(),
        into context: inout TepCore.GraphicsContext,
        size: CGSize
    ) {
        let width = max(40.0, Double(size.width))
        let height = max(40.0, Double(size.height))
        let entries = expanded(entries, configuration)
        guard !entries.isEmpty else { return }
        let colors = TepChartColors(entries, configuration)
        let showLegend = colors.showsLegend(configuration)
        let legendH: Double = showLegend && !colors.groups.isEmpty ? 22.0 : 0.0

        // SectorMark (Pie / Donut) rendering path
        let sectorEntries = entries.filter { $0.kind == .sector }
        if !sectorEntries.isEmpty {
            let frame = CGRect(x: 0, y: configuration.legendIsBelow ? 0 : legendH, width: width, height: height - legendH)
            drawSectors(sectorEntries, colors, in: frame, into: &context)
            if showLegend { drawLegend(colors, configuration, size, into: &context) }
            return
        }

        let layout = layout(entries: entries, configuration: configuration, size: size)
        draw(.whole, of: layout, entries: entries, configuration: configuration, size: size, into: &context)
    }

    /// Draws a chart with axes, or a part of one that scrolls.
    @MainActor
    static func draw(
        _ part: TepChartPart, of layout: TepChartLayout, entries: [_TepChartMarkEntry], configuration: _TepChartConfiguration, size: CGSize,
        into context: inout TepCore.GraphicsContext
    ) {
        let colors = TepChartColors(entries, configuration)
        drawPlot(layout, entries: configuration.styles.applied(to: entries), configuration: configuration, part: part, color: colors.color, into: &context)
        if part.hasFixed, colors.showsLegend(configuration) { drawLegend(colors, configuration, size, into: &context) }
    }

    static func layout(entries: [_TepChartMarkEntry], configuration: _TepChartConfiguration, size: CGSize) -> TepChartLayout {
        let colors = TepChartColors(entries, configuration), hasLegend = colors.showsLegend(configuration) && !colors.groups.isEmpty
        return TepChartLayout(entries: entries, configuration: configuration, size: size, legend: hasLegend ? 22 : 0)
    }

    @MainActor
    private static func drawLegend(
        _ colors: TepChartColors, _ configuration: _TepChartConfiguration, _ size: CGSize, into context: inout TepCore.GraphicsContext
    ) {
        let width = max(40, Double(size.width)), y = configuration.legendIsBelow ? max(40, Double(size.height)) - 16 : 4
        var cursorX = 12.0
        for g in colors.groups {
            if cursorX > width - 48 { break }
            let col = colors.byGroup[g] ?? defaultPalette[0]
            let swatch = LayoutRect(x: cursorX, y: y, width: 10.0, height: 10.0)
            context.fill(TepCore.Path(roundedRect: swatch, cornerRadius: 2.0), with: .color(col))
            TepChartAxisLayout.draw([_DrawnText(g)], at: CGPoint(x: cursorX + 14, y: y + 5), anchor: .leading, into: &context)
            cursorX += Double(g.count) * 6.5 + 26.0
        }
    }
}

/// The color of every group, in the order in which the app has them.
struct TepChartColors {
    private(set) var groups: [String] = []
    private(set) var byGroup: [String: TepCore.Color]
    private var numbers: [String: Double] = [:]

    init(_ entries: [_TepChartMarkEntry], _ configuration: _TepChartConfiguration) {
        byGroup = configuration.foregroundStyleMapping
        let styles = configuration.styles, colors = styles.colors.isEmpty ? TepChartRenderer.defaultPalette : styles.colors
        var seen = Set<String>(), names: [String] = []
        for entry in entries {
            guard let group = entry.foregroundGroup ?? entry.series, seen.insert(group).inserted else { continue }
            if let key = entry.foregroundKey, let color = styles.color?.value(key) { byGroup[group] = color }
            if let number = entry.foregroundKey?.numericValue { numbers[group] = number } else { names.append(group) }
        }
        names = styles.colorDomain.all(names)
        for (index, name) in names.enumerated() where byGroup[name] == nil {
            byGroup[name] = styles.color?.value(.categorical(name)) ?? colors[index % colors.count]
        }
        groups = names
        // Numbers have a color by how large they are, and dates by how late.
        if let low = numbers.values.min(), let high = numbers.values.max() {
            let isDate = entries.contains { if case .date? = $0.foregroundKey { true } else { false } }
            for (group, number) in numbers where byGroup[group] == nil {
                byGroup[group] = styles.color(at: styles.colorDomain.part(number, of: low...high, isDate: isDate))
            }
            groups += numbers.sorted { $0.value < $1.value }.map(\.key)
        }
    }

    /// The color of a value, if it is one of the chart's.
    func color(_ value: _TepChartAxisValue) -> TepCore.Color? { byGroup[value.labelText] }

    func color(_ entry: _TepChartMarkEntry, _ index: Int) -> TepCore.Color {
        if let color = entry.color ?? (entry.foregroundGroup ?? entry.series).flatMap({ byGroup[$0] }) { return color }
        let palette = TepChartRenderer.defaultPalette
        return palette[entry.kind == .sector ? index % palette.count : 0]
    }

    func showsLegend(_ configuration: _TepChartConfiguration) -> Bool { configuration.showLegend ?? (groups.count > 1) }
}

/// What of a chart to draw.
enum TepChartPart {
    case whole
    /// What stays where it is while the rest scrolls: titles, legend, and the labels of the other axis.
    case fixed
    /// What scrolls, as far as it is in this part of the chart.
    case scrolling(CGRect)

    var hasFixed: Bool { if case .scrolling = self { false } else { true } }
    var hasMarks: Bool { if case .fixed = self { false } else { true } }
    var window: CGRect? { if case .scrolling(let window) = self { window } else { nil } }
}

/// Cross-platform pure-Swift Canvas-backed Chart view usable directly on any platform
/// (and backing `TepCharts.Chart` on Android, Windows, and Linux).
package struct TepChartCanvasView: TepCore.View {
    package let entries: [_TepChartMarkEntry]
    package let configuration: _TepChartConfiguration

    nonisolated package init(
        entries: [_TepChartMarkEntry],
        configuration: _TepChartConfiguration = _TepChartConfiguration()
    ) {
        self.entries = entries
        self.configuration = configuration
    }

    package var body: some TepCore.View {
        TepCore.Canvas { context, size in
            TepChartRenderer.render(entries: entries, configuration: configuration, into: &context, size: size)
        } symbols: {
            TepChartRenderer.pictures(entries)
        }
        .speaking(entries)
    }
}
