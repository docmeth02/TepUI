#if os(Windows)
import Foundation
import TepCharts
import TepCore
import TepWinUI

/// Charts with their axes, names, annotations and views as symbols. The harness looks at where the parts are.
struct ChartsDemoView: View {
    private struct Sale: Identifiable {
        let id = UUID()
        let month: String, shop: String, count: Double
    }

    private let sales = [
        Sale(month: "Jan", shop: "North", count: 20), Sale(month: "Jan", shop: "South", count: 30),
        Sale(month: "Feb", shop: "North", count: 40), Sale(month: "Feb", shop: "South", count: 10),
        Sale(month: "Mar", shop: "North", count: 25), Sale(month: "Mar", shop: "South", count: 45),
    ]

    private var stacked: some View {
        Chart(sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sold", sale.count))
                .foregroundStyle(by: .value("Shop", sale.shop))
        }
        .chartXAxisLabel("Month")
        .chartYAxisLabel("Sold")
    }

    private var line: some View {
        Chart {
            ForEach(0..<6, id: \.self) { day in
                LineMark(x: .value("Day", day), y: .value("Height", Double(day * day)))
                PointMark(x: .value("Day", day), y: .value("Height", Double(day * day)))
                    .symbol { Circle().fill(Color.orange).frame(width: 12, height: 12) }
            }
            RuleMark(y: .value("Limit", 16)).foregroundStyle(.red)
                .annotation(position: .top, alignment: .leading) { Text("Limit").font(.caption) }
        }
        .chartXAxisLabel("Day")
    }

    private var sideways: some View {
        Chart(sales.prefix(3)) { sale in
            BarMark(x: .value("Sold", sale.count), y: .value("Place", "\(sale.month) \(sale.shop)"))
                .foregroundStyle(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing))
                .annotation(position: .trailing) { Text("\(Int(sale.count))") }
        }
    }

    private var ring: some View {
        Chart(sales.prefix(4)) { sale in
            SectorMark(angle: .value("Sold", sale.count), innerRadius: .ratio(0.5), angularInset: 1)
                .foregroundStyle(by: .value("Which", "\(sale.month) \(sale.shop)"))
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                stacked.accessibilityIdentifier("stacked")
                line.accessibilityIdentifier("line")
            }
            HStack(spacing: 16) {
                sideways.accessibilityIdentifier("sideways")
                ring.accessibilityIdentifier("ring")
            }
        }
        .padding(16)
    }
}

@_cdecl("tepui_demo_create_winui_charts_session")
public func tepui_demo_create_winui_charts_session() -> UInt64 {
    TepUIThread.withUIThread { TepWinUISessionRegistry.shared.createSession { ChartsDemoView() } } ?? 0
}
#endif
