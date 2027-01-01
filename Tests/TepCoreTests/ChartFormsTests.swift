#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))
import Foundation
import Testing
@testable import TepCharts
@testable import TepCore

/// Scales with a domain, labels that lie or stand, plots of a collection, and what a screen reader says.
@MainActor
@Suite("Forms of charts")
struct ChartFormsTests {
    private struct Fruit { var name: String, low: Double, high: Double, width: CGFloat, day: Date, note: String, isHidden = false }
    private let fruits = [
        Fruit(name: "Pear", low: 1, high: 3, width: 10, day: Date(timeIntervalSince1970: 0), note: "ripe"),
        Fruit(name: "Apple", low: 2, high: 5, width: 20, day: Date(timeIntervalSince1970: 86_400), note: "green", isHidden: true),
    ]

    private func bars() -> AnyChartContent {
        AnyChartContent(erasing: ForEach(fruits, id: \.name) { fruit in
            BarMark(x: .value("Fruit", fruit.name), y: .value("Weight", fruit.high)).foregroundStyle(by: .value("Fruit", fruit.name))
                .symbol(by: .value("Fruit", fruit.name)).lineStyle(by: .value("Fruit", fruit.name)).symbolSize(by: .value("Weight", fruit.high))
        })
    }

    /// The configuration that a view gives the charts in it, and what a proxy finds.
    private func proxy(_ chart: some View) throws -> ChartProxy {
        var found: ChartProxy?
        let view = chart.chartOverlay { proxy in
            let _ = found = proxy
            Color.clear
        }
        let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
        reconciler.mount(view.frame(width: 300, height: 200))
        reconciler.flushIfNeeded()
        return try #require(found)
    }

    private func color(_ proxy: ChartProxy, _ name: String) -> Color? { proxy.foregroundStyle(for: name)?._resolvedColorValue.map { Color($0) } }

    @Test("A domain gives names their colors in its order, and the legend has all of them")
    func domains() throws {
        let colors = [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 1, blue: 0), Color(red: 0, green: 0, blue: 1)]
        let one = try proxy(Chart { bars() }.chartForegroundStyleScale(domain: ["Apple", "Pear", "Plum"], range: colors))
        #expect(one.foregroundStyleDomain(dataType: String.self) == ["Apple", "Pear", "Plum"])
        #expect(color(one, "Apple") == colors[0])
        #expect(color(one, "Pear") == colors[1])
        let mapped = try proxy(Chart { bars() }.chartForegroundStyleScale(domain: ["Plum", "Apple", "Pear"]) { $0 == "Pear" ? colors[2] : colors[0] })
        #expect(color(mapped, "Pear") == colors[2])
        #expect(mapped.foregroundStyleDomain(dataType: String.self) == ["Plum", "Apple", "Pear"])
    }

    @Test("Numbers get a color by their place in the domain, also bent and backwards")
    func numbers() {
        let whole = (0.0...100.0).domain(nil)
        #expect(whole.part(25, of: 0...1) == 0.25)
        #expect(whole.part(200, of: 0...1) == 1)
        #expect((1.0...100.0).domain(.log).part(10, of: 0...1) == 0.5)
        #expect([100.0, 0].domain(nil).part(25, of: 0...1) == 0.75)
        #expect(AutomaticScaleDomain.automatic(includesZero: false).domain(nil).part(15, of: 10...20) == 0.5)
        #expect(TepChartDomain().part(15, of: 10...20) == 0.75)
    }

    @Test("Shapes, lines and sizes follow a domain or what the app says for a value")
    func looks() throws {
        let proxy = try proxy(Chart { bars() }
            .chartSymbolScale(domain: ["Apple", "Pear"], range: [BasicChartSymbolShape.square, .diamond])
            .chartLineStyleScale { (name: String) in StrokeStyle(lineWidth: CGFloat(name.count)) }
            .chartSymbolSizeScale(domain: 0...10, range: 0...CGFloat(100)))
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(proxy.symbol(for: "Pear")?.path(in: rect) == TepChartShape.path("diamond", in: rect))
        #expect(proxy.symbolDomain(dataType: String.self) == ["Apple", "Pear"])
        #expect(proxy.lineStyle(for: "Apple")?.lineWidth == 5)
        #expect(proxy.symbolSize(for: 5.0) == 50)
        #expect(proxy.symbolSizeDomain(dataType: Double.self) == [3, 5])
        #expect(proxy.lineStyleDomain(dataType: String.self) == ["Pear", "Apple"])
    }

    @Test("An app changes the range that an axis finds")
    func inferredDomain() throws {
        let points = Chart(0..<5, id: \.self) { PointMark(x: .value("x", $0), y: .value("y", $0)) }
        let proxy = try proxy(points.chartXScale(domain: .automatic(dataType: Int.self) { $0.append(20) }))
        #expect(try #require(proxy.xDomain(dataType: Double.self).last) >= 20)
    }

    private func texts(_ axis: AxisMarks) -> [(text: String, place: LayoutPoint)] {
        var configuration = _TepChartConfiguration(), context = GraphicsContext()
        configuration.xAxis = TepChartAxis(axis._axisMarks)
        configuration.yAxis = TepChartAxis([])
        configuration.showLegend = false
        let entries = (0..<5).map { _TepChartMarkEntry(kind: .point, x: .numeric(Double($0)), y: .numeric(Double($0))) }
        TepChartRenderer.render(entries: entries, configuration: configuration, into: &context, size: CGSize(width: 400, height: 300))
        return context.commands.compactMap { if case .drawText(let text, let place, _, _, _, _, _) = $0 { (text, place) } else { nil } }
    }

    @Test("Labels keep the distance, the side and the direction that an app asks for")
    func labels() throws {
        let values = [0, 1, 2, 3, 4]
        let usual = texts(AxisMarks(values: values)), beside = texts(AxisMarks(values: values) { _ in AxisValueLabel(anchor: .topLeading) })
        #expect(usual.map(\.text) == ["0", "1", "2", "3", "4"])
        #expect(try #require(beside.first).place.x > #require(usual.first).place.x + 3)
        let few = texts(AxisMarks(values: values) { _ in AxisValueLabel(collisionResolution: .greedy(minimumSpacing: 100)) })
        #expect(few.map(\.text) == ["0", "2", "4"])
        #expect(texts(AxisMarks(values: .automatic(minimumStride: 3.0))).map(\.text) == ["0"])
        // Turned texts are drawn around the origin.
        let standing = texts(AxisMarks(values: values) { value in AxisValueLabel("Long \(value.index)", orientation: .vertical) })
        #expect(standing.count == 5 && standing.allSatisfy { $0.place.x == 0 })
    }

    @Test("Ticks reach to the end of the labels, which stay beside them")
    func ticks() {
        func room(_ length: AxisTick.Length) -> Double {
            let marks = AxisMarks(values: [0, 1]) { _ in
                AxisTick(length: length)
                AxisValueLabel("Two")
            }
            return TepChartAxisLayout(TepChartAxis(marks._axisMarks), scale: TepChartScale(values: [.numeric(0), .numeric(1)], fixed: nil, order: nil, includesZero: false, rounds: false))
                .room(isOpposite: false, isVertical: false)
        }
        #expect(room(.automatic) == room(.label) + 4)
        #expect(room(.longestLabel(extendPastBy: 6)) == room(.label) + 6)
    }

    @Test("Plots of a collection take ranges, units, one value for all, and widths of their elements")
    func plots() throws {
        let ranges = BarPlot(fruits, x: .value("Weight", \.low, \.high), y: .value("Fruit", \.name), height: .fixed(\.width))._tepChartEntries
        #expect(ranges.map(\.xSpan) == [1...3, 2...5])
        #expect(ranges.map(\.thickness) == [.fixed(10), .fixed(20)])
        let days = PointPlot(fruits, x: .value("Day", \.day, unit: .day), y: .value("All", 4.0))._tepChartEntries
        #expect(days.map(\.xUnit) == [.day, .day] && days.map(\.y) == [.numeric(4), .numeric(4)])
        let wide = RectanglePlot(fruits, x: .value("Fruit", \.name), yStart: .value("Low", \.low), yEnd: .value("High", \.high), width: 5)._tepChartEntries
        #expect(wide.map(\.yStart) == [.numeric(1), .numeric(2)] && wide[0].thickness == .fixed(5))
        #expect(AreaPlot(fruits, xStart: .value("Low", \.low), xEnd: .value("High", \.high), y: .value("Day", \.day))._tepChartEntries.count == 2)
    }

    private func spoken(_ content: some ChartContent) -> String { TepChartSpoken.text(content._tepChartEntries) }

    @Test("A screen reader says the values of the marks, or what the app says instead")
    func spokenMarks() {
        #expect(spoken(bars()) == "Fruit: Pear, Weight: 3; Fruit: Apple, Weight: 5")
        #expect(spoken(BarPlot(fruits, x: .value("Fruit", \.name), y: .value("Weight", \.high)).accessibilityValue(\.note).accessibilityHidden(\.isHidden))
            == "Fruit: Pear, ripe")
        #expect(spoken(Plot { bars() }.accessibilityLabel("Fruit").accessibilityValue("two kinds")) == "Fruit, two kinds")
        #expect(spoken(SectorMark(angle: .value("Votes", 7)).foregroundStyle(by: .value("Party", "Red"))) == "Red, Votes: 7")
        #expect(spoken(bars().accessibilityHidden(true)).isEmpty)
        let many = ForEach(0..<100, id: \.self) { LineMark(x: .value("Day", $0), y: .value("Steps", $0 * 10)) }
        #expect(spoken(many) == "Day: 0 – 99, Steps: 0 – 990")
    }

    @Test("The drawing of a chart has that text, and the app's own goes before it")
    func spokenChart() throws {
        func label(_ view: some View) -> [String] {
            let backend = MockBackend(autoFlush: true), reconciler = Reconciler(backend: backend)
            reconciler.mount(view)
            reconciler.flushIfNeeded()
            return backend.findWidgets { _ in true }.compactMap { $0.descriptor.properties.accessibilityLabel }
        }
        #expect(label(Chart { bars() }) == ["Fruit: Pear, Weight: 3; Fruit: Apple, Weight: 5"])
        #expect(label(Chart { bars() }.accessibilityLabel("Fruit by weight")) == ["Fruit by weight"])
    }

    @Test("A point without a value on one axis is in the middle there, or where the app says")
    func pointsOnOneAxis() throws {
        func place(_ mark: PointMark, _ at: (TepChartLayout, CGPoint) -> Bool) throws -> Bool {
            let layout = TepChartLayout(entries: mark._tepChartEntries, configuration: _TepChartConfiguration(), size: CGSize(width: 400, height: 300), legend: 0)
            return at(layout, try #require(layout.point(mark._tepChartEntries[0])))
        }
        #expect(try place(PointMark(x: .value("x", 3))) { $1.y == $0.plot.midY })
        #expect(try place(PointMark(x: .value("x", 3), y: 20)) { $1.y == $0.plot.minY + 20 })
        #expect(try place(PointMark(y: .value("y", 3))) { $1.x == $0.plot.midX })
    }
}
#endif
