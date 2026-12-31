import Foundation
import TepCore

/// One part of a pie or a ring, with the places that Apple's have.
struct TepChartSector {
    var center: CGPoint
    /// From the center, in points. Zero for a pie.
    var inner: Double
    var outer: Double
    /// Clockwise, in radians.
    var start: Double
    var end: Double
    /// From each of the two straight edges.
    var inset = 0.0
    var corner = 0.0

    /// Where something in the middle of it is.
    var middle: CGPoint { point((start + end) / 2, inner + (outer - inner) * 0.618) }

    func point(_ angle: Double, _ radius: Double) -> CGPoint {
        CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }

    var path: TepCore.Path {
        let sweep = end - start, isWhole = sweep > 2 * .pi - 0.0001
        guard outer > 0.01, outer > inner, sweep > 0.0001 else { return TepCore.Path() }
        let inset = isWhole ? 0 : self.inset, corner = isWhole ? 0 : max(0, min(self.corner, outer / 10, (outer - inner) / 2))
        /// How far a point is from the edge's angle, if it is `distance` from the edge and `radius` from the center.
        func turn(_ distance: Double, _ radius: Double) -> Double { asin(min(1, distance / max(radius, 0.01))) }
        var points: [CGPoint] = []
        func arc(_ from: Double, _ to: Double, _ radius: Double, around middle: CGPoint) {
            let steps = max(2, Int((abs(to - from) / (.pi / 60)).rounded(.up)))
            for step in 0...steps {
                let angle = from + (to - from) * Double(step) / Double(steps)
                points.append(CGPoint(x: middle.x + cos(angle) * radius, y: middle.y + sin(angle) * radius))
            }
        }

        // Along the outside, then back along the inside. Each corner is a circle that touches both of its lines.
        let place = outer - corner, away = turn(inset + corner, place)
        guard away * 2 < sweep else { return TepCore.Path() }
        if corner > 0 { arc(start - .pi / 2, start + away, corner, around: point(start + away, place)) }
        arc(start + away, end - away, outer, around: center)
        if corner > 0 { arc(end - away, end + .pi / 2, corner, around: point(end - away, place)) }

        let within = inner + corner, turned = turn(inset + corner, within)
        if inner > 0.5, turned * 2 < sweep {
            if corner > 0 { arc(end + .pi / 2, end - turned + .pi, corner, around: point(end - turned, within)) }
            arc(end - turned, start + turned, inner, around: center)
            if corner > 0 { arc(start + turned + .pi, start + .pi * 3 / 2, corner, around: point(start + turned, within)) }
        } else if !isWhole {
            // Where the two edges meet.
            points.append(point((start + end) / 2, inset > 0 ? min(outer, inset / max(sin(sweep / 2), 0.01)) : 0))
        }
        var path = TepCore.Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

extension _TepChartMarkEntry.Thickness {
    /// As a distance from the center of a pie that is `whole` from there to its edge.
    func radius(of whole: Double, automatic: Double) -> Double {
        let radius = switch self {
        case .automatic: automatic
        case .fixed(let radius): radius
        case .ratio(let part): whole * part
        case .inset(let inset): whole - inset
        }
        return min(max(0, radius), whole)
    }
}

extension TepChartRenderer {
    @MainActor
    static func drawSectors(
        _ entries: [_TepChartMarkEntry], _ colors: TepChartColors, in frame: CGRect, into context: inout TepCore.GraphicsContext
    ) {
        let total = entries.compactMap(\.angle).filter { $0 > 0 }.reduce(0, +)
        guard total > 0 else { return }
        // Some room for what is written around it.
        let hasOutside = entries.contains { $0.annotations.contains { $0.place != .center } }
        let radius = max(4, min(frame.width, frame.height) / 2 - (hasOutside ? 24 : 0))
        var angle = -Double.pi / 2, sectors: [(index: Int, entry: _TepChartMarkEntry, sector: TepChartSector)] = []
        for (index, entry) in entries.enumerated() {
            let end = angle + max(0, entry.angle ?? 0) / total * 2 * .pi, offset = entry.details.offset
            sectors.append((index, entry, TepChartSector(
                center: CGPoint(x: frame.midX + offset.xStart, y: frame.midY + offset.yStart),
                inner: entry.thickness.radius(of: radius, automatic: radius * entry.innerRadiusRatio),
                outer: entry.height.radius(of: radius, automatic: radius * entry.outerRadiusRatio),
                start: angle, end: end, inset: entry.angularInset, corner: entry.hasCornerRadius ? entry.cornerRadius : 0
            )))
            angle = end
        }
        for (index, entry, sector) in sectors.sorted(by: { ($0.entry.details.zIndex, $0.index) < ($1.entry.details.zIndex, $1.index) }) {
            let path = sector.path
            var inner = entry.details.applied(to: context, path)
            inner.opacity *= entry.opacity
            inner.fill(path, with: entry.details.paint?.shading ?? .color(colors.color(entry, index)))
            for (number, annotation) in entry.annotations.enumerated() {
                let place = annotation.place == .center ? sector.middle : sector.point((sector.start + sector.end) / 2, sector.outer + 14)
                draw(annotation, tag: TepChartView.tag(ofMark: index, annotation: number), at: place, anchor: .center, into: &context)
            }
        }
    }
}
