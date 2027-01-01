import Foundation
import TepCore

#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))

/// A type whose values have a place on an axis.
public protocol Plottable {
    associatedtype PrimitivePlottable: PrimitivePlottableProtocol
    var primitivePlottable: PrimitivePlottable { get }
    init?(primitivePlottable: PrimitivePlottable)
}

/// The types that a chart itself knows: numbers, dates and strings.
public protocol PrimitivePlottableProtocol {
    nonisolated var _axisValue: _TepChartAxisValue { get }
    nonisolated static func _at(_ value: _TepChartAxisValue) -> Self?
}

extension Plottable where Self: PrimitivePlottableProtocol {
    nonisolated public var primitivePlottable: Self { self }
    nonisolated public init?(primitivePlottable: Self) { self = primitivePlottable }
}

extension Plottable where Self: RawRepresentable, RawValue == String {
    nonisolated public var primitivePlottable: String { rawValue }
    nonisolated public init?(primitivePlottable: String) { self.init(rawValue: primitivePlottable) }
}

extension Plottable {
    package nonisolated var tepChartAxisValue: _TepChartAxisValue { primitivePlottable._axisValue }
    /// The value at a place on the axis.
    package nonisolated static func at(_ value: _TepChartAxisValue) -> Self? {
        PrimitivePlottable._at(value).flatMap { Self(primitivePlottable: $0) }
    }
}

extension BinaryFloatingPoint where Self: PrimitivePlottableProtocol {
    nonisolated public var _axisValue: _TepChartAxisValue { .numeric(Double(self)) }
    nonisolated public static func _at(_ value: _TepChartAxisValue) -> Self? { if case .numeric(let number) = value { Self(number) } else { nil } }
}

extension BinaryInteger where Self: PrimitivePlottableProtocol {
    nonisolated public var _axisValue: _TepChartAxisValue { .numeric(Double(self)) }
    nonisolated public static func _at(_ value: _TepChartAxisValue) -> Self? {
        if case .numeric(let number) = value { Self(exactly: number.rounded()) } else { nil }
    }
}

extension Double: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = Double }
extension Float: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = Float }
extension CGFloat: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = CGFloat }
extension Int: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int }
extension Int8: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int8 }
extension Int16: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int16 }
extension Int32: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int32 }
extension Int64: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = Int64 }
extension UInt: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt }
extension UInt8: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt8 }
extension UInt16: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt16 }
extension UInt32: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt32 }
extension UInt64: Plottable, PrimitivePlottableProtocol { public typealias PrimitivePlottable = UInt64 }

extension String: Plottable, PrimitivePlottableProtocol {
    public typealias PrimitivePlottable = String
    nonisolated public var _axisValue: _TepChartAxisValue { .categorical(self) }
    nonisolated public static func _at(_ value: _TepChartAxisValue) -> String? { if case .categorical(let name) = value { name } else { nil } }
}

extension Date: Plottable, PrimitivePlottableProtocol {
    public typealias PrimitivePlottable = Date
    nonisolated public var _axisValue: _TepChartAxisValue { .date(self) }
    nonisolated public static func _at(_ value: _TepChartAxisValue) -> Date? { if case .date(let date) = value { date } else { nil } }
}

extension Decimal: Plottable {
    nonisolated public var primitivePlottable: Double { NSDecimalNumber(decimal: self).doubleValue }
    nonisolated public init?(primitivePlottable: Double) { self.init(primitivePlottable) }
}

/// A value, or a range of them, with its name.
public struct PlottableValue<Value: Plottable>: Sendable {
    package let label: String
    package let axisValue: _TepChartAxisValue
    /// Where a range ends.
    var axisEnd: _TepChartAxisValue?
    /// A date with a unit is that whole day, month or so.
    var unit: Calendar.Component?

    nonisolated init(_ label: String, _ value: Value, to end: Value? = nil, unit: Calendar.Component? = nil) {
        self.label = label
        axisValue = value.tepChartAxisValue
        axisEnd = end?.tepChartAxisValue
        self.unit = unit
    }

    nonisolated public static func value(_ labelKey: TepCore.LocalizedStringKey, _ value: Value) -> Self {
        Self(labelKey.stringValue, value)
    }

    nonisolated public static func value(_ label: TepCore.Text, _ value: Value) -> Self { Self(label.content, value) }

    @_disfavoredOverload
    nonisolated public static func value<L: StringProtocol>(_ label: L, _ value: Value) -> Self { Self(String(label), value) }
}

public extension PlottableValue where Value == Date {
    nonisolated static func value(
        _ labelKey: TepCore.LocalizedStringKey, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil
    ) -> Self {
        Self(labelKey.stringValue, date, unit: unit)
    }

    nonisolated static func value(_ label: TepCore.Text, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> Self {
        Self(label.content, date, unit: unit)
    }

    @_disfavoredOverload
    nonisolated static func value<L: StringProtocol>(_ label: L, _ date: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> Self {
        Self(String(label), date, unit: unit)
    }
}

public extension PlottableValue where Value: Comparable {
    nonisolated static func value(_ labelKey: TepCore.LocalizedStringKey, _ range: Range<Value>) -> Self {
        Self(labelKey.stringValue, range.lowerBound, to: range.upperBound)
    }

    nonisolated static func value(_ label: TepCore.Text, _ range: Range<Value>) -> Self {
        Self(label.content, range.lowerBound, to: range.upperBound)
    }

    @_disfavoredOverload
    nonisolated static func value<L: StringProtocol>(_ label: L, _ range: Range<Value>) -> Self {
        Self(String(label), range.lowerBound, to: range.upperBound)
    }
}
#endif
