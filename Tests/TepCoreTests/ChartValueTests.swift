#if !((os(macOS) || os(iOS)) && canImport(Charts))
import Foundation
import Testing
@testable import TepCharts
import TepCore

private enum Fruit: String, Plottable, CaseIterable { case apple = "Apple", pear = "Pear" }

private struct Weight: Plottable, Equatable {
    var grams: Double
    var primitivePlottable: Double { grams / 1000 }
    init(grams: Double) { self.grams = grams }
    init?(primitivePlottable: Double) { grams = primitivePlottable * 1000 }
}

@MainActor private final class Goal { var value = 7.0 }

/// Its body reads what only the main actor may.
private struct Threshold: ChartContent {
    let goal: Goal
    var body: some ChartContent {
        RuleMark(y: .value("Goal", goal.value))
        if goal.value > 5 { PointMark(x: .value("Day", 1), y: .value("Goal", goal.value)) }
    }
}

@Suite("Charts: values and marks of an app's own")
@MainActor
struct ChartValueTests {
    @Test("Labels of plotted values are keys if they are literals")
    func plottedLabels() {
        let grouped = TepCore.LocalizedStringKey("\(1234) files").stringValue, variable = "5% off"
        #expect(grouped != "1234 files")
        #expect(PlottableValue.value("\(1234) files", 1).label == grouped)
        #expect(PlottableValue.value(variable, 1).label == variable)
        #expect(PlottableValue.value(Text("Size"), 1).label == "Size")
        #expect(PlottableValue.value("\(1234) files", Date(), unit: .day).label == grouped)
    }

    @Test("An app's own types have a place on an axis, and come back from it")
    func ownPlottables() {
        let bar = BarMark(x: .value("Fruit", Fruit.pear), y: .value("Weight", Weight(grams: 1500)))._tepChartEntries[0]
        #expect(bar.x == .categorical("Pear") && bar.y == .numeric(1.5))
        #expect(AxisValue(stringValue: "Apple").as(Fruit.self) == .apple)
        #expect(AxisValue(stringValue: "Plum").as(Fruit.self) == nil)
        #expect(AxisValue(numericValue: 2).as(Weight.self) == Weight(grams: 2000))
        #expect(AxisValue(numericValue: 3).as(UInt8.self) == 3 && AxisValue(numericValue: 300).as(UInt8.self) == nil)
        #expect(AxisValue(numericValue: 2.5).as(Decimal.self) == 2.5 && AxisValue(numericValue: 2.5).as(String.self) == nil)
    }

    @Test("Marks of an app's own have a body of others, and take modifiers")
    func ownContent() {
        let goal = Goal()
        let chart = Chart { Threshold(goal: goal).foregroundStyle(.red) }
        #expect(chart.entries.map(\.kind) == [.rule, .point])
        #expect(chart.entries.allSatisfy { $0.color == .red })
        goal.value = 3
        #expect(Threshold(goal: goal)._tepChartEntries.map(\.kind) == [.rule])
    }

    @Test("Bars and rectangles fill a range, and points are in its middle")
    func ranges() {
        let bar = BarMark(x: .value("Size", 10..<20), y: .value("Count", 4))._tepChartEntries[0]
        #expect(bar.x == .numeric(15) && bar.xSpan == 10...20 && bar.y == .numeric(4))
        let lying = BarMark(x: .value("Count", 4), y: .value("Size", 10..<20))._tepChartEntries[0]
        #expect(lying.y == .numeric(15) && lying.ySpan == 10...20 && lying.x == .numeric(4))
        let cell = RectangleMark(x: .value("A", 0..<1), y: .value("B", 2..<3))._tepChartEntries[0]
        #expect(cell.xStart == .numeric(0) && cell.xEnd == .numeric(1) && cell.yStart == .numeric(2) && cell.yEnd == .numeric(3))
        #expect(PointMark(x: .value("Size", 10..<20), y: .value("Count", 4))._tepChartEntries[0].x == .numeric(15))
    }

    @Test("A histogram's bars fill their bins and are as high as their counts")
    func histogram() throws {
        let bins = NumberBins(thresholds: [0, 10, 20, 40])
        let entries = [1, 2, 4].enumerated().map { BarMark(x: .value("Size", bins[$0]), y: .value("Count", $1))._tepChartEntries[0] }
        let layout = TepChartLayout(entries: entries, configuration: _TepChartConfiguration(), size: CGSize(width: 400, height: 300), legend: 0)
        #expect(layout.x.domain == 0...40)
        let rects = try entries.enumerated().map { try #require(layout.rect(ofBar: $0, $1, gap: layout.gap(entries))) }
        #expect(abs(rects[0].minX - layout.plot.minX) < 1 && abs(rects[2].maxX - layout.plot.maxX) < 1)
        #expect(abs(rects[1].minX - rects[0].maxX - 1) < 0.01 && abs(rects[2].width + 1 - 2 * (rects[0].width + 1)) < 0.01)
        #expect(abs(rects[2].height - 4 * rects[0].height) < 0.01)

        let days = DateBins(thresholds: [Date(timeIntervalSince1970: 1_780_000_000), Date(timeIntervalSince1970: 1_780_086_400)])
        let day = BarMark(x: .value("Day", days[0]), y: .value("Count", 3))._tepChartEntries
        let dates = TepChartLayout(entries: day, configuration: _TepChartConfiguration(), size: CGSize(width: 400, height: 300), legend: 0)
        #expect(dates.x.isDate && dates.x.domain == 1_780_000_000...1_780_086_400)
    }

    @Test("Bins have round edges and hold every value")
    func bins() {
        let data = [1.2, 3.4, 9.9, 14, 19.5]
        let bins = NumberBins(data: data, desiredCount: 4)
        #expect(bins.thresholds == [0, 5, 10, 15, 20])
        #expect(data.map { bins.index(for: $0) } == [0, 0, 1, 2, 3])
        #expect(data.allSatisfy { bins[bins.index(for: $0)].contains($0) })
        #expect(bins.index(for: 20) == 3 && bins[3].contains(20) && !bins[2].contains(15))
        #expect(NumberBins(size: 10, range: 3...27).thresholds == [0, 10, 20, 30])
        #expect(NumberBins(range: 0...10, desiredCount: 40).thresholds == Array(0...10), "whole numbers have no smaller bins")
        #expect(NumberBins(range: 0.0...1.0, count: 4).thresholds == [0, 0.25, 0.5, 0.75, 1])
        #expect(NumberBins(data: [Double]()).isEmpty)
        #expect(!NumberBins(data: [5.0]).isEmpty)
        let bar = BarMark(x: .value("Size", bins[1]), y: .value("Count", 2))._tepChartEntries[0]
        #expect(bar.xSpan == 5...10)
    }

    @Test("Bins of dates are days, months or years")
    func dateBins() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        func date(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)) ?? .distantPast
        }
        // The clocks change on March 29.
        let days = DateBins(unit: .day, range: date(3, 28, 9)...date(3, 30, 9), calendar: calendar)
        #expect(days.thresholds == [date(3, 28), date(3, 29), date(3, 30), date(3, 31)])
        #expect(days.index(for: date(3, 29, 23)) == 1)
        let months = DateBins(range: date(1, 10)...date(6, 20), desiredCount: 6, calendar: calendar)
        #expect(months.thresholds == (1...7).map { date($0, 1) })
    }
}
#endif
