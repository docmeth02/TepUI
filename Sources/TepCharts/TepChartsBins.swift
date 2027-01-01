import Foundation
import TepCore

#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))

/// The values from one threshold to the next. The last bin also has its upper bound.
public struct ChartBinRange<Bound: Comparable>: RangeExpression {
    public let lowerBound: Bound
    public let upperBound: Bound
    let isLast: Bool

    public func contains(_ element: Bound) -> Bool {
        element >= lowerBound && (element < upperBound || isLast && element == upperBound)
    }

    public func relative<C: Collection>(to collection: C) -> Range<Bound> where Bound == C.Index {
        lowerBound..<(isLast ? collection.index(after: upperBound) : upperBound)
    }
}

extension ChartBinRange: Equatable {}
extension ChartBinRange: Hashable where Bound: Hashable {}
extension ChartBinRange: Sendable where Bound: Sendable {}

public extension PlottableValue where Value: Comparable {
    nonisolated static func value(_ labelKey: LocalizedStringKey, _ range: ChartBinRange<Value>) -> Self {
        Self(labelKey.stringValue, range.lowerBound, to: range.upperBound)
    }

    nonisolated static func value(_ label: Text, _ range: ChartBinRange<Value>) -> Self {
        Self(label.content, range.lowerBound, to: range.upperBound)
    }

    @_disfavoredOverload
    nonisolated static func value<L: StringProtocol>(_ label: L, _ range: ChartBinRange<Value>) -> Self {
        Self(String(label), range.lowerBound, to: range.upperBound)
    }
}

/// Which bin a value is in. Values beyond the thresholds have an index beyond the bins.
private nonisolated func bin<Value: Comparable>(of value: Value, in thresholds: [Value]) -> Int {
    if value == thresholds.last { return Swift.max(0, thresholds.count - 2) }
    return (thresholds.firstIndex { $0 > value } ?? thresholds.count) - 1
}

/// Ranges of numbers, for a histogram.
public struct NumberBins<Value: Comparable & Numeric>: RandomAccessCollection, Equatable {
    public let thresholds: [Value]

    nonisolated public init(thresholds: [Value]) { self.thresholds = thresholds }

    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(0, thresholds.count - 1) }
    public subscript(position: Int) -> ChartBinRange<Value> {
        ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], isLast: position == endIndex - 1)
    }
    public func index(for value: Value) -> Int { bin(of: value, in: thresholds) }

    /// Multiples of `size` around `range`.
    private nonisolated static func multiples(of size: Double, around range: ClosedRange<Double>) -> [Double] {
        guard size > 0, range.lowerBound.isFinite, range.upperBound.isFinite else { return [] }
        let first = (range.lowerBound / size).rounded(.down), last = Swift.max(first + 1, (range.upperBound / size).rounded(.up))
        return stride(from: first, through: last, by: 1).map { $0 * size }
    }

    private nonisolated static func round(_ range: ClosedRange<Double>, _ count: Int, _ minimum: Double, isWhole: Bool) -> [Double] {
        let size = TepChartScale.step(from: range.lowerBound, to: range.upperBound, count: Swift.max(1, count))
        return multiples(of: Swift.max(size, minimum, isWhole ? 1 : 0), around: range)
    }
}

extension NumberBins: Sendable where Value: Sendable {}

/// As many bins as a histogram of so many values usually has (Sturges).
private nonisolated func usualCount(_ values: Int) -> Int { Int(log2(Double(Swift.max(1, values))).rounded(.up)) + 1 }

public extension NumberBins where Value: BinaryFloatingPoint {
    nonisolated init(size: Value, range: ClosedRange<Value>) {
        self.init(thresholds: Self.multiples(of: Double(size), around: Double(range.lowerBound)...Double(range.upperBound)).map { Value($0) })
    }

    nonisolated init(range: ClosedRange<Value>, count: Int) {
        let size = (range.upperBound - range.lowerBound) / Value(Swift.max(1, count))
        self.init(thresholds: (0...Swift.max(1, count)).map { range.lowerBound + Value($0) * size })
    }

    nonisolated init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) {
        let whole = Double(range.lowerBound)...Double(range.upperBound)
        self.init(thresholds: Self.round(whole, desiredCount, Double(minimumStride), isWhole: false).map { Value($0) })
    }

    nonisolated init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) {
        guard let low = data.min(), let high = data.max() else {
            self.init(thresholds: [])
            return
        }
        self.init(range: low...high, desiredCount: desiredCount ?? usualCount(data.count), minimumStride: minimumStride)
    }
}

public extension NumberBins where Value: BinaryInteger {
    nonisolated init(size: Value, range: ClosedRange<Value>) {
        self.init(thresholds: Self.multiples(of: Double(size), around: Double(range.lowerBound)...Double(range.upperBound)).map { Value($0) })
    }

    nonisolated init(range: ClosedRange<Value>, count: Int) {
        let size = Swift.max(1, (Double(range.upperBound - range.lowerBound) / Double(Swift.max(1, count))).rounded(.up))
        self.init(thresholds: (0...Swift.max(1, count)).map { range.lowerBound + Value($0) * Value(size) })
    }

    nonisolated init(range: ClosedRange<Value>, desiredCount: Int = 10, minimumStride: Value = 0) {
        let whole = Double(range.lowerBound)...Double(range.upperBound)
        self.init(thresholds: Self.round(whole, desiredCount, Double(minimumStride), isWhole: true).map { Value($0) })
    }

    nonisolated init(data: [Value], desiredCount: Int? = nil, minimumStride: Value = 0) {
        guard let low = data.min(), let high = data.max() else {
            self.init(thresholds: [])
            return
        }
        self.init(range: low...high, desiredCount: desiredCount ?? usualCount(data.count), minimumStride: minimumStride)
    }
}

/// Ranges of dates, for a histogram.
public struct DateBins: RandomAccessCollection, Equatable, Sendable {
    public let thresholds: [Date]

    nonisolated public init(thresholds: [Date]) { self.thresholds = thresholds }

    nonisolated public init(timeInterval: TimeInterval, range: ClosedRange<Date>) {
        let whole = range.lowerBound.timeIntervalSinceReferenceDate...range.upperBound.timeIntervalSinceReferenceDate
        thresholds = NumberBins(size: timeInterval, range: whole).thresholds.map { Date(timeIntervalSinceReferenceDate: $0) }
    }

    nonisolated public init(
        unit: Calendar.Component, by stride: Int = 1, range: ClosedRange<Date>, calendar: Calendar = .autoupdatingCurrent
    ) {
        let start = calendar.dateInterval(of: unit, for: range.lowerBound)?.start ?? range.lowerBound
        var dates = [start]
        while dates[dates.count - 1] < range.upperBound || dates.count < 2,
              let next = calendar.date(byAdding: unit, value: dates.count * Swift.max(1, stride), to: start), next > dates[dates.count - 1] {
            dates.append(next)
        }
        thresholds = dates
    }

    nonisolated public init(range: ClosedRange<Date>, desiredCount: Int = 10, calendar: Calendar = .autoupdatingCurrent) {
        let seconds = range.upperBound.timeIntervalSince(range.lowerBound) / Double(Swift.max(1, desiredCount))
        let day = 86_400.0
        let units: [(Double, Calendar.Component, Int)] = [
            (1, .second, 1), (5, .second, 5), (15, .second, 15), (30, .second, 30), (60, .minute, 1), (300, .minute, 5), (900, .minute, 15),
            (1800, .minute, 30), (3600, .hour, 1), (10_800, .hour, 3), (21_600, .hour, 6), (43_200, .hour, 12), (day, .day, 1), (2 * day, .day, 2),
            (7 * day, .weekOfYear, 1), (30.4 * day, .month, 1), (91.3 * day, .month, 3), (365.25 * day, .year, 1),
        ]
        // The closest in proportion.
        let best = units.min { abs(log($0.0 / Swift.max(1, seconds))) < abs(log($1.0 / Swift.max(1, seconds))) } ?? units[0]
        let years = best.1 == .year ? Swift.max(1, Int(TepChartScale.step(from: 0, to: seconds / (365.25 * day), count: 1))) : best.2
        self.init(unit: best.1, by: years, range: range, calendar: calendar)
    }

    nonisolated public init(data: [Date], desiredCount: Int? = nil, calendar: Calendar = .autoupdatingCurrent) {
        guard let low = data.min(), let high = data.max() else {
            self.init(thresholds: [])
            return
        }
        self.init(range: low...high, desiredCount: desiredCount ?? usualCount(data.count), calendar: calendar)
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { Swift.max(0, thresholds.count - 1) }
    public subscript(position: Int) -> ChartBinRange<Date> {
        ChartBinRange(lowerBound: thresholds[position], upperBound: thresholds[position + 1], isLast: position == endIndex - 1)
    }
    public func index(for value: Date) -> Int { bin(of: value, in: thresholds) }
}
#endif
