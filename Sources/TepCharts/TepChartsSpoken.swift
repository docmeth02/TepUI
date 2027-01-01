import Foundation
import TepCore

// What a screen reader says of a chart. The chart is one drawing, so it has one text for all of its marks.

enum TepChartSpoken {
    /// The values of each mark, or of many marks only what they go from and to.
    static func text(_ entries: [_TepChartMarkEntry]) -> String {
        let entries = entries.filter { !$0.details.spoken.isHidden && !$0.isSampled }
        var marks: [String] = []
        for entry in entries.prefix(limit + 1) {
            let text = text(entry)
            if !text.isEmpty, marks.last != text { marks.append(text) }
        }
        return entries.count > limit ? summary(entries) : marks.joined(separator: "; ")
    }

    static let limit = 24

    private static func text(_ entry: _TepChartMarkEntry) -> String {
        let spoken = entry.details.spoken
        let x = value(entry.xLabel, [entry.xStart, entry.x ?? entry.xEnd], entry.xUnit)
        let y = value(entry.yLabel, [entry.yStart, entry.y ?? entry.yEnd ?? entry.angle.map { .numeric($0) }], entry.yUnit)
        // As on Apple's platforms, the label is where the mark is, and the value how high.
        let group = entry.foregroundGroup ?? entry.series, isKnown = group.map { [entry.x, entry.y].compactMap { $0?.labelText }.contains($0) } ?? true
        return [spoken.label ?? ([isKnown ? nil : group, x].compactMap { $0 }.joined(separator: ", ")), spoken.value ?? y]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private static func value(_ label: String?, _ ends: [_TepChartAxisValue?], _ unit: Calendar.Component?) -> String? {
        let ends = ends.compactMap { $0 }.map { TepChartScale.label($0, unit: unit) }
        guard !ends.isEmpty else { return nil }
        return [label, ends.joined(separator: " – ")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ": ")
    }

    private static func summary(_ entries: [_TepChartMarkEntry]) -> String {
        func axis(_ label: KeyPath<_TepChartMarkEntry, String?>, _ values: (_TepChartMarkEntry) -> [_TepChartAxisValue?], _ unit: Calendar.Component?) -> String? {
            let values = entries.flatMap(values).compactMap { $0 }
            let least = values.min { ($0.numericValue ?? 0) < ($1.numericValue ?? 0) }, greatest = values.max { ($0.numericValue ?? 0) < ($1.numericValue ?? 0) }
            // Names have an order, but no least.
            let isNamed = values.first?.numericValue == nil
            return value(entries.lazy.compactMap { $0[keyPath: label] }.first, isNamed ? [values.first, values.last] : [least, greatest], unit)
        }
        return [
            axis(\.xLabel, { [$0.xStart, $0.x, $0.xEnd] }, entries.first?.xUnit), axis(\.yLabel, { [$0.yStart, $0.y, $0.yEnd] }, entries.first?.yUnit),
        ].compactMap { $0 }.joined(separator: ", ")
    }
}

extension TepCore.Canvas {
    /// The drawing of a chart, with its text.
    @MainActor @TepCore.ViewBuilder
    func speaking(_ entries: [_TepChartMarkEntry]) -> some TepCore.View {
        let text = TepChartSpoken.text(entries)
        if text.isEmpty { self } else { accessibilityLabel(TepCore.Text(verbatim: text)) }
    }
}

#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))
public extension ChartContent {
    nonisolated func accessibilityLabel(_ label: Text) -> AnyChartContent { detailed { $0.spoken.label = label.content } }
    nonisolated func accessibilityLabel(_ labelKey: LocalizedStringKey) -> AnyChartContent { accessibilityLabel(Text(labelKey)) }
    @_disfavoredOverload
    nonisolated func accessibilityLabel<S: StringProtocol>(_ label: S) -> AnyChartContent { accessibilityLabel(Text(verbatim: String(label))) }

    nonisolated func accessibilityValue(_ valueDescription: Text) -> AnyChartContent { detailed { $0.spoken.value = valueDescription.content } }
    nonisolated func accessibilityValue(_ valueKey: LocalizedStringKey) -> AnyChartContent { accessibilityValue(Text(valueKey)) }
    @_disfavoredOverload
    nonisolated func accessibilityValue<S: StringProtocol>(_ value: S) -> AnyChartContent { accessibilityValue(Text(verbatim: String(value))) }

    nonisolated func accessibilityHidden(_ hidden: Bool) -> AnyChartContent { detailed { $0.spoken.isHidden = hidden } }
}

/// Marks that belong together. A label or value for all of them is said once.
public struct Plot<Content: ChartContent>: _PrimitiveChartContent {
    public let _tepChartEntries: [_TepChartMarkEntry]
    nonisolated public init(@ChartContentBuilder content: () -> Content) { _tepChartEntries = content()._tepChartEntries }
}

/// The looks that the chart's scales give values.
public extension ChartProxy {
    nonisolated func foregroundStyle<P: Plottable>(for value: P) -> AnyShapeStyle? {
        colors?.color(value.tepChartAxisValue).map { AnyShapeStyle($0) }
    }

    nonisolated func lineStyle<P: Plottable>(for value: P) -> StrokeStyle? { looks?.line(value.tepChartAxisValue.labelText) }
    nonisolated func symbolSize<P: Plottable>(for value: P) -> CGFloat? { looks.map { CGFloat($0.area(value.tepChartAxisValue)) } }

    nonisolated func symbol<P: Plottable>(for value: P) -> AnyChartSymbolShape? {
        looks?.symbol(value.tepChartAxisValue.labelText).map { AnyChartSymbolShape(DrawnSymbol(shape: $0)) }
    }

    nonisolated func foregroundStyleDomain<P: Plottable>(dataType: P.Type) -> [P] { Self.named(colors?.groups) }
    nonisolated func symbolDomain<P: Plottable>(dataType: P.Type) -> [P] { Self.named(looks?.symbols) }
    nonisolated func lineStyleDomain<P: Plottable>(dataType: P.Type) -> [P] { Self.named(looks?.lines) }
    nonisolated func symbolSizeDomain<P: Plottable>(dataType: P.Type) -> [P] {
        guard let numbers = looks?.numbers else { return Self.named(looks?.sizes) }
        return [numbers.lowerBound, numbers.upperBound].compactMap { P.at(.numeric($0)) }
    }

    nonisolated private static func named<P: Plottable>(_ names: [String]?) -> [P] { (names ?? []).compactMap { P.at(.categorical($0)) } }
    nonisolated private var looks: TepChartLooks? { styled.map { TepChartLooks($0.configuration.styles, $0.entries) } }
    nonisolated private var colors: TepChartColors? { styled.map { TepChartColors($0.entries, $0.configuration) } }
}

private struct DrawnSymbol: ChartSymbolShape {
    let shape: TepChartShape
    nonisolated var perceptualUnitRect: CGRect { shape.unit }
    nonisolated func path(in rect: CGRect) -> TepCore.Path { shape.path(rect) }
}
#endif
