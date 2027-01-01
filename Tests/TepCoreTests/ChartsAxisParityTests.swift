// On Apple platforms, TepCharts is Apple's Charts.
#if !(os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS))
import Foundation
import Testing
import TepCore
@testable import TepCharts

@Suite("Chart axes and legends")
struct ChartsAxisParityTests {
    @MainActor
    @Test("TepCharts supports AxisMarks with automatic desiredCount, overflowResolution, chartLegend(position:spacing:), and ChartProxy.plotFrame")
    func chartsSurfaceParity() {
        let chart = Chart {
            RuleMark(x: .value("Index", 1))
                .annotation(
                    position: .top,
                    overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                ) {
                    Text("Marker")
                }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text("\(Int(v))")
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits))
                    .font(.caption)
            }
        }
        .chartLegend(position: .bottom, spacing: 4)

        let proxy = ChartProxy(plotSize: CGSize(width: 200, height: 100), xDomain: 0...10)
        #expect(proxy.plotFrame != nil)
        let midpoint: Int? = proxy.value(atX: 100)
        #expect(midpoint == 5)
        #expect(chart.configuration.showLegend == true)
    }

    @MainActor
    @Test("Points have shapes of the app's own, and borders")
    func ownSymbols() {
        struct Half: ChartSymbolShape {
            nonisolated var perceptualUnitRect: CGRect { CGRect(x: 0, y: 0, width: 0.5, height: 1) }
            nonisolated func path(in rect: CGRect) -> Path { Path(rect) }
        }
        func bounds(_ content: AnyChartContent) -> CGRect? { content._tepChartEntries[0].symbol?.path(at: CGPoint(x: 200, y: 100), size: 40).boundingRect }
        let point = PointMark(x: .value("x", 1), y: .value("y", 1))
        #expect(bounds(point.symbol(Half())) == CGRect(x: 180, y: 80, width: 20, height: 40))
        #expect(bounds(point.symbol(.square)).map { abs($0.width - 40) < 0.01 } == true)
        for border in [bounds(point.symbol(.circle.strokeBorder(lineWidth: 4))), bounds(point.symbol(Circle().strokeBorder(lineWidth: 4)))] {
            #expect(border.map { abs($0.width - 45.14) < 0.3 } == true, "\(String(describing: border))")
        }
        _ = Chart { point.symbol(by: .value("s", "a")) }.chartSymbolScale(["a": .square]).chartSymbolScale(range: [.circle, .plus])
            .chartSymbolScale(range: [Half(), Circle()] as [any ChartSymbolShape])
    }

    @MainActor
    @Test("Marks are made in all of Apple's ways")
    func initializers() {
        let day = PlottableValue.value("Day", Date(timeIntervalSince1970: 0)), one = PlottableValue.value("One", 1), two = PlottableValue.value("Two", 2.5)
        let chart = Chart {
            BarMark(x: .value("Size", 10)).foregroundStyle(by: .value("Kind", "a"))
            BarMark(y: .value("Size", 10), stacking: .normalized)
            BarMark(xStart: day, xEnd: day, y: .value("Task", "a"), height: 12)
            BarMark(xStart: one, xEnd: one, yStart: 10, yEnd: 20)
            BarMark(x: day, y: two, width: .ratio(0.5)).position(by: .value("Kind", "a"), axis: .horizontal, span: .ratio(0.8))
            RectangleMark(x: one, yStart: two, yEnd: two, width: 8)
            RectangleMark(xStart: one, xEnd: one, y: two, height: 1.5)
            RectangleMark(xStart: day, xEnd: day)
            RectangleMark(yStart: one, yEnd: one)
            RectangleMark(xStart: 0, xEnd: 20, yStart: 0, yEnd: 20)
            RuleMark(x: day, yStart: 20)
            RuleMark(xStart: 5, y: one)
            AreaMark(xStart: one, xEnd: one, y: two, series: .value("Series", "a"))
            SectorMark(angle: one, innerRadius: .ratio(0.618), outerRadius: .inset(10), angularInset: 1.5).cornerRadius(4)
            LineMark(x: one, y: two).symbol { Image(systemName: "star") }.zIndex(1).blur(radius: 1).shadow(radius: 2)
        }
        .chartXAxis { AxisMarks { _ in AxisValueLabel().offset(x: 4, y: -2); AxisGridLine() } }
        #expect(chart.entries.count == 15)
        #expect(chart.entries[0].x?.numericValue == 10 && chart.entries[0].y == nil)
        #expect(chart.entries[3].details.edges?.yEnd == 20 && chart.entries[10].details.edges?.yStart == 20)
        #expect(chart.entries[13].height == .inset(10))
    }

    @MainActor
    private func texts(_ backend: MockBackend) -> [String] {
        backend.findWidgets { $0.descriptor.kind == .canvas }.flatMap { $0.descriptor.properties.canvasCommands ?? [] }.compactMap {
            if case .drawText(let text, _, _, _, _, _, _) = $0 { text } else { nil }
        }
    }

    @MainActor
    @Test("AxisMarks decide what is drawn, and modifiers outside of another modifier reach the chart")
    func axisMarksAreDrawn() {
        struct Screen: View {
            var body: some View {
                Chart {
                    BarMark(x: .value("Fruit", "Apple"), y: .value("Count", 40)).annotation { Text(verbatim: "forty") }
                    BarMark(x: .value("Fruit", "Pear"), y: .value("Count", 20))
                }
                .frame(width: 300, height: 200)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 25, 50]) { value in
                        AxisGridLine()
                        AxisValueLabel { if let count = value.as(Int.self) { Text(verbatim: "\(count) pcs") } }
                    }
                }
                .chartYScale(domain: 0...50)
                .chartXAxisLabel("Fruits")
            }
        }
        let backend = MockBackend()
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Screen())
        let drawn = texts(backend)
        for text in ["0 pcs", "25 pcs", "50 pcs", "forty", "Apple", "Pear"] { #expect(drawn.contains(text), "\(text) in \(drawn)") }
        #expect(!drawn.contains("40"))
        #expect(backend.widgets.values.contains { $0.descriptor.properties.text == "Fruits" }, "the title is a view")
    }

    @MainActor
    @Test("A proxy turns places into values and back")
    func proxy() {
        let layout = TepChartRenderer.layout(
            entries: Chart { BarMark(x: .value("Fruit", "Apple"), y: .value("Count", 40)); BarMark(x: .value("Fruit", "Pear"), y: .value("Count", 20)) }.entries,
            configuration: _TepChartConfiguration(), size: CGSize(width: 300, height: 200)
        )
        let proxy = ChartProxy(layout, in: CGRect(x: 5, y: 5, width: 300, height: 200))
        #expect(proxy.value(atX: proxy.plotSize.width * 0.75, as: String.self) == "Pear")
        #expect(proxy.value(atX: -1, as: String.self) == nil)
        let place = proxy.position(for: (x: "Apple", y: 20.0))
        #expect(place?.x == proxy.plotSize.width / 4)
        #expect(place.flatMap { proxy.value(atY: $0.y, as: Double.self) }.map { abs($0 - 20) < 0.01 } == true)
    }
}
#endif
