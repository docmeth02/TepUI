import Foundation
import TepCore

/// The shape of a chart's points.
struct TepChartShape: Equatable, Sendable {
    /// Empty for a shape of an app's own. Those can't be compared.
    let name: String
    /// Where in a square of size 1 the shape is, so that it looks as large as the square.
    let unit: CGRect
    let path: @Sendable (CGRect) -> TepCore.Path

    nonisolated init(name: String = "", unit: CGRect, path: @escaping @Sendable (CGRect) -> TepCore.Path) {
        (self.name, self.unit, self.path) = (name, unit, path)
    }

    /// One that all charts know.
    nonisolated init(_ name: String) { self.init(name: name, unit: Self.circle) { Self.path(name, in: $0) } }

    nonisolated static func == (one: TepChartShape, other: TepChartShape) -> Bool { !one.name.isEmpty && one.name == other.name }

    func path(at center: CGPoint, size: Double) -> TepCore.Path {
        path(CGRect(
            x: center.x + (unit.minX - 0.5) * size, y: center.y + (unit.minY - 0.5) * size, width: unit.width * size, height: unit.height * size
        ))
    }

    /// As wide as a circle with the area of the square.
    nonisolated static let circle = CGRect(x: 0, y: 0, width: 1, height: 1).insetBy(dx: 0.5 - 1 / Double.pi.squareRoot(), dy: 0.5 - 1 / Double.pi.squareRoot())

    nonisolated static func path(_ name: String, in rect: CGRect) -> TepCore.Path {
        let half = min(rect.width, rect.height) / 2
        func polygon(_ count: Int, turned: Double = 0, inner: Double? = nil) -> TepCore.Path {
            var path = TepCore.Path()
            let corners = inner == nil ? count : count * 2
            path.addLines((0..<corners).map { index in
                let angle = -Double.pi / 2 + turned + Double(index) * 2 * .pi / Double(corners)
                let radius = half * 1.06 * (index % 2 == 1 ? inner ?? 1 : 1)
                return CGPoint(x: rect.midX + cos(angle) * radius, y: rect.midY + sin(angle) * radius)
            })
            path.closeSubpath()
            return path
        }
        return switch name {
        case "square": TepCore.Path(rect.insetBy(dx: rect.width / 2 * (1 - 1 / circle.width), dy: rect.height / 2 * (1 - 1 / circle.height)))
        case "triangle": polygon(3)
        case "diamond": polygon(4)
        case "pentagon": polygon(5)
        case "asterisk": polygon(6, inner: 0.4)
        case "plus": polygon(4, inner: 0.35)
        case "cross": polygon(4, turned: .pi / 4, inner: 0.35)
        default: TepCore.Path(ellipseIn: rect)
        }
    }
}

#if !((os(macOS) || os(iOS) || os(tvOS) || os(watchOS) || os(visionOS)) && canImport(Charts))
/// A shape for the points of a chart.
public protocol ChartSymbolShape: TepCore.Shape {
    /// Where in a square of size 1 the shape is, so that it looks as large as the square.
    nonisolated var perceptualUnitRect: CGRect { get }
}

extension TepCore.Circle: ChartSymbolShape {
    nonisolated public var perceptualUnitRect: CGRect { TepChartShape.circle }
}

extension ChartSymbolShape where Self == BasicChartSymbolShape {
    nonisolated public static var circle: BasicChartSymbolShape { BasicChartSymbolShape("circle") }
    nonisolated public static var square: BasicChartSymbolShape { BasicChartSymbolShape("square") }
    nonisolated public static var triangle: BasicChartSymbolShape { BasicChartSymbolShape("triangle") }
    nonisolated public static var diamond: BasicChartSymbolShape { BasicChartSymbolShape("diamond") }
    nonisolated public static var pentagon: BasicChartSymbolShape { BasicChartSymbolShape("pentagon") }
    nonisolated public static var plus: BasicChartSymbolShape { BasicChartSymbolShape("plus") }
    nonisolated public static var cross: BasicChartSymbolShape { BasicChartSymbolShape("cross") }
    nonisolated public static var asterisk: BasicChartSymbolShape { BasicChartSymbolShape("asterisk") }
}

public struct BasicChartSymbolShape: ChartSymbolShape, Hashable, Sendable {
    nonisolated let name: String
    nonisolated fileprivate init(_ name: String) { self.name = name }

    nonisolated public var perceptualUnitRect: CGRect { TepChartShape.circle }
    nonisolated public func path(in rect: CGRect) -> TepCore.Path { TepChartShape.path(name, in: rect) }

    nonisolated public func strokeBorder(lineWidth: CGFloat = 1) -> some ChartSymbolShape {
        SymbolBorder(shape: self, style: TepCore.StrokeStyle(lineWidth: lineWidth))
    }
}

extension ChartSymbolShape where Self: InsettableShape {
    nonisolated public func strokeBorder(lineWidth: CGFloat = 1) -> some ChartSymbolShape { strokeBorder(style: TepCore.StrokeStyle(lineWidth: lineWidth)) }
    nonisolated public func strokeBorder(style: TepCore.StrokeStyle) -> some ChartSymbolShape { SymbolBorder(shape: self, style: style) }
}

/// The line lies within the shape.
private struct SymbolBorder<S: ChartSymbolShape>: ChartSymbolShape {
    nonisolated(unsafe) let shape: S
    nonisolated let style: TepCore.StrokeStyle

    nonisolated init(shape: S, style: TepCore.StrokeStyle) { (self.shape, self.style) = (shape, style) }

    nonisolated var perceptualUnitRect: CGRect { shape.perceptualUnitRect }
    nonisolated func path(in rect: CGRect) -> TepCore.Path {
        shape.path(in: rect.insetBy(dx: style.lineWidth / 2, dy: style.lineWidth / 2)).strokedPath(style)
    }
}

public struct AnyChartSymbolShape: ChartSymbolShape {
    nonisolated(unsafe) private let shape: any ChartSymbolShape
    nonisolated public init(_ content: any ChartSymbolShape) { shape = content }
    nonisolated public var perceptualUnitRect: CGRect { shape.perceptualUnitRect }
    nonisolated public func path(in rect: CGRect) -> TepCore.Path { shape.path(in: rect) }
}

extension TepChartShape {
    nonisolated init(of shape: any ChartSymbolShape) {
        if let known = shape as? BasicChartSymbolShape { self.init(known.name) } else {
            nonisolated(unsafe) let shape = shape
            self.init(unit: shape.perceptualUnitRect) { shape.path(in: $0) }
        }
    }
}
#endif
