import Foundation
import TepCore

// What few marks have: views as symbols and annotations, offsets in points, an order, and effects.

/// A view that a chart draws as a picture. It is made anew with each content of the chart.
final class TepChartView: Equatable, @unchecked Sendable {
    let view: TepCore.AnyView
    nonisolated init(_ view: some TepCore.View) { self.view = TepCore.AnyView(view) }
    nonisolated static func == (one: TepChartView, other: TepChartView) -> Bool { one === other }

    /// The tag of a mark's symbol, or of one of its annotations.
    static func tag(ofMark index: Int, annotation: Int? = nil) -> String { annotation.map { "\(index) \($0)" } ?? "\(index)" }
}

/// A gradient as large as the mark. Kept apart, as most marks have only a color.
final class TepChartPaint: Equatable, Sendable {
    let shading: TepCore.GraphicsContext.Shading
    nonisolated init(_ shading: TepCore.GraphicsContext.Shading) { self.shading = shading }
    nonisolated static func == (one: TepChartPaint, other: TepChartPaint) -> Bool { one === other || one.shading == other.shading }
}

/// A shape that a mark is cut to, in the mark's frame.
final class TepChartClip: Equatable, Sendable {
    let path: @Sendable (CGRect) -> TepCore.Path
    let style: TepCore.FillStyle
    nonisolated init(_ shape: some TepCore.Shape, _ style: TepCore.FillStyle) {
        nonisolated(unsafe) let shape: any TepCore.Shape = shape
        (path, self.style) = ({ shape.path(in: $0) }, style)
    }
    nonisolated static func == (one: TepChartClip, other: TepChartClip) -> Bool { one === other }
}

struct TepChartMarkDetails: Equatable, Sendable {
    /// Edges of the mark in points from the left and upper edge of the plot.
    struct Edges: Equatable, Sendable {
        var xStart, xEnd, yStart, yEnd: Double?
        nonisolated init(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
            (self.xStart, self.xEnd) = (xStart.map { Double($0) }, xEnd.map { Double($0) })
            (self.yStart, self.yEnd) = (yStart.map { Double($0) }, yEnd.map { Double($0) })
        }
    }

    /// In points, to the right and down, for each edge of the mark.
    struct Offset: Equatable, Sendable {
        var xStart = 0.0, xEnd = 0.0, yStart = 0.0, yEnd = 0.0

        mutating func keepLength(_ axis: TepCore.Axis) {
            if axis == .horizontal, xStart != xEnd { (xStart, xEnd) = (0, 0) }
            if axis == .vertical, yStart != yEnd { (yStart, yEnd) = (0, 0) }
        }

        /// The start is the left or upper of two places, whichever value is there.
        func horizontal(_ one: Double, _ two: Double) -> (Double, Double) { one <= two ? (one + xStart, two + xEnd) : (one + xEnd, two + xStart) }
        func vertical(_ one: Double, _ two: Double) -> (Double, Double) { one <= two ? (one + yStart, two + yEnd) : (one + yEnd, two + yStart) }

        func applied(to rect: CGRect) -> CGRect {
            guard self != Offset() else { return rect }
            return CGRect(x: rect.minX + xStart, y: rect.minY + yStart, width: rect.width + xEnd - xStart, height: rect.height + yEnd - yStart).standardized
        }
    }

    struct Shadow: Equatable, Sendable {
        var color: TepCore.Color
        var radius: Double
        var x: Double
        var y: Double
    }

    var symbol: TepChartView?
    var paint: TepChartPaint?
    /// The gradient is as large as the plot.
    var alignsWithPlot = false
    var clip: TepChartClip?
    var edges: Edges?
    /// The room for bars that are side by side.
    var span = _TepChartMarkEntry.Thickness.automatic
    var offset = Offset()
    var zIndex = 0.0
    var shadow: Shadow?
    var blur = 0.0

    /// What a screen reader says instead of the mark's values.
    struct Spoken: Equatable, Sendable {
        var label: String?
        var value: String?
        var isHidden = false
    }
    var spoken = Spoken()

    /// `context` with the effects of the mark, which fills `path`.
    func applied(to context: TepCore.GraphicsContext, _ path: TepCore.Path? = nil) -> TepCore.GraphicsContext {
        guard shadow != nil || blur > 0 || clip != nil else { return context }
        var context = context
        if let shadow { context.addFilter(.shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y)) }
        if blur > 0 { context.addFilter(.blur(radius: blur)) }
        if let clip, let path { context.clip(to: clip.path(path.boundingRect), style: clip.style) }
        return context
    }
}

extension TepChartRenderer {
    private struct Picture: Identifiable {
        let id: String
        let view: TepCore.AnyView
    }

    @MainActor
    private static func views(_ entries: [_TepChartMarkEntry]) -> [Picture] {
        guard entries.contains(where: { $0.details.symbol != nil || $0.annotations.contains { $0.view != nil } }) else { return [] }
        return entries.enumerated().flatMap { index, entry in
            let symbol = entry.details.symbol.map {
                // As on Apple's platforms, a shape without a color of its own doesn't have the mark's.
                Picture(id: TepChartView.tag(ofMark: index), view: TepCore.AnyView($0.view.foregroundStyle(defaultPalette[0])))
            }
            return [symbol].compactMap { $0 } + entry.annotations.enumerated().compactMap { number, annotation in
                annotation.view.map { Picture(id: TepChartView.tag(ofMark: index, annotation: number), view: $0.view) }
            }
        }
    }

    /// The views in a chart, as symbols of its canvas, which doesn't find tags within a view type of our own.
    @MainActor
    static func pictures(_ entries: [_TepChartMarkEntry]) -> some TepCore.View {
        TepCore.ForEach(views(entries)) { $0.view.tag($0.id) }
    }
}

#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))
public extension ChartContent {
    nonisolated internal func detailed(_ change: (inout TepChartMarkDetails) -> Void) -> AnyChartContent {
        AnyChartContent(_tepChartEntries.map { entry in
            var copy = entry
            change(&copy.details)
            return copy
        })
    }

    /// Each point has a picture of this view, in colors of its own.
    nonisolated func symbol<V: View>(@ViewBuilder symbol: () -> V) -> AnyChartContent {
        let view = TepChartView(symbol())
        return detailed { $0.symbol = view }
    }

    nonisolated func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyChartContent { offset(xStart: x, xEnd: x, yStart: y, yEnd: y) }
    nonisolated func offset(_ value: CGSize) -> AnyChartContent { offset(x: value.width, y: value.height) }
    nonisolated func offset(x: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0) -> AnyChartContent {
        offset(xStart: x, xEnd: x, yStart: yStart, yEnd: yEnd)
    }
    nonisolated func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, y: CGFloat = 0) -> AnyChartContent {
        offset(xStart: xStart, xEnd: xEnd, yStart: y, yEnd: y)
    }
    nonisolated func offset(xStart: CGFloat = 0, xEnd: CGFloat = 0, yStart: CGFloat = 0, yEnd: CGFloat = 0) -> AnyChartContent {
        detailed {
            $0.offset.xStart += Double(xStart)
            $0.offset.xEnd += Double(xEnd)
            $0.offset.yStart += Double(yStart)
            $0.offset.yEnd += Double(yEnd)
        }
    }

    /// Marks with a higher value are in front of all with a lower one. A line has the value of its first mark.
    nonisolated func zIndex(_ value: Double) -> AnyChartContent { detailed { $0.zIndex = value } }

    /// Cuts each mark to a shape in the mark's frame.
    nonisolated func clipShape(_ shape: some Shape, style: FillStyle = FillStyle()) -> AnyChartContent {
        let clip = TepChartClip(shape, style)
        return detailed { $0.clip = clip }
    }

    /// Gradients are as large as the plot, not as each mark.
    nonisolated func alignsMarkStylesWithPlotArea(_ aligns: Bool = true) -> AnyChartContent { detailed { $0.alignsWithPlot = aligns } }

    /// Each mark's effects are for all of it already, so this changes nothing.
    nonisolated func compositingLayer() -> AnyChartContent { AnyChartContent(_tepChartEntries) }

    nonisolated func blur(radius: CGFloat) -> AnyChartContent { detailed { $0.blur = Double(radius) } }

    nonisolated func shadow(
        color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0
    ) -> AnyChartContent {
        detailed { $0.shadow = .init(color: color, radius: Double(radius), x: Double(x), y: Double(y)) }
    }
}
#endif
