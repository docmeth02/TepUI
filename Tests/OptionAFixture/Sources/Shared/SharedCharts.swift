import Charts
import SwiftUI

/// A category, a measure and marks of an app's own.
enum Fruit: String, Plottable, CaseIterable, Identifiable {
    case apple = "Apple", pear = "Pear"
    var id: Self { self }
}

struct Weight: Plottable {
    var grams: Double
    var primitivePlottable: Double { grams / 1000 }
    init(grams: Double) { self.grams = grams }
    init?(primitivePlottable: Double) { grams = primitivePlottable * 1000 }
}

struct Threshold: ChartContent {
    let limit: Double
    var body: some ChartContent {
        RuleMark(y: .value("Limit", limit)).foregroundStyle(.red)
        if limit > 1 { PointMark(x: .value("Fruit", Fruit.apple), y: .value("Limit", limit)) }
    }
}

struct OwnCharts: View {
    let sizes: [Double]
    let days: [Date]

    var body: some View {
        Chart {
            ForEach(Fruit.allCases) { fruit in
                BarMark(x: .value("Fruit", fruit), y: .value("Weight", Weight(grams: 1200)))
                    .foregroundStyle(by: .value("Fruit", fruit))
            }
            Threshold(limit: 2)
        }
        .chartForegroundStyleScale([Fruit.apple: Color.red, Fruit.pear: Color.green])
        histogram
        Chart(0..<5, id: \.self) { index in
            LineMark(x: .value("Day", index), y: .value("Size", Double(index * index)))
                .interpolationMethod(.catmullRom(alpha: 0.5))
            LineMark(x: .value("Day", index), y: .value("Half", UInt8(index)), series: .value("Line", "half"))
                .interpolationMethod(.cardinal(tension: 0.4))
        }
    }

    @ViewBuilder var histogram: some View {
        let bins = NumberBins(data: sizes, desiredCount: 8)
        let groups = Dictionary(grouping: sizes, by: bins.index(for:)).sorted { $0.key < $1.key }
        Chart(groups, id: \.key) { group in
            BarMark(x: .value("Size", bins[group.key]), y: .value("Count", group.value.count))
        }
        let weeks = DateBins(unit: .weekOfYear, range: (days.min() ?? .now)...(days.max() ?? .now))
        Chart(Array(weeks.enumerated()), id: \.offset) { week in
            BarMark(x: .value("Week", week.element), y: .value("Count", days.filter(week.element.contains).count))
        }
    }
}

/// Scales, labels and ticks in the forms that Apple's framework has.
@available(macOS 15, iOS 18, *)
struct ScaledCharts: View {
    struct Reading: Identifiable { let id: Int; let name: String; let low: Double; let high: Double; let width: CGFloat; let day: Date }
    let readings: [Reading]

    var body: some View {
        Chart(readings) { reading in
            PointMark(x: .value("Day", reading.day, unit: .day), y: .value("High", reading.high))
                .foregroundStyle(by: .value("Name", reading.name)).symbol(by: .value("Name", reading.name))
                .cornerRadius(4, style: .circular)
                .accessibilityLabel(reading.name).accessibilityValue(Text("\(Int(reading.high)) degrees"))
                .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) { Text(reading.name) }
        }
        .chartForegroundStyleScale(domain: ["Oslo", "Rome"], range: [Color.blue, Color.red])
        .chartSymbolScale(domain: ["Oslo", "Rome"]) { (name: String) in name == "Oslo" ? BasicChartSymbolShape.circle : .square }
        .chartYScale(domain: .automatic(dataType: Double.self) { $0.append(40) })
        .chartXAxis {
            AxisMarks(preset: .aligned, values: .stride(by: .day)) { value in
                AxisGridLine()
                AxisTick(length: .label(extendPastBy: 4))
                AxisValueLabel(anchor: .topLeading, collisionResolution: .greedy(priority: 1, minimumSpacing: 8), orientation: .vertical) { Text("\(value.index)") }
            }
        }
        .chartYAxis { AxisMarks(values: .automatic(minimumStride: 5.0, desiredCount: 4)) }
        .chartOverlay { proxy in
            if let style = proxy.foregroundStyle(for: "Oslo") { Rectangle().fill(style).frame(width: 4, height: 4) }
        }
        Chart {
            BarPlot(readings, x: .value("Range", \.low, \.high), y: .value("Name", \.name), height: .fixed(\.width))
                .foregroundStyle(by: .value("High", \.high))
            Plot { RuleMark(x: .value("Limit", 30.0)) }.accessibilityHidden(true)
        }
        .chartForegroundStyleScale(range: Gradient(colors: [.blue, .red]))
    }
}
