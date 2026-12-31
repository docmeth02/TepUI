import Foundation
import Testing
@testable import TepCore

@MainActor
@Suite("Scroll transitions")
struct ScrollTransitionTests {
    /// The opacity of a view of 100 points with this much of it in a scroll view of 250.
    private func opacity(_ configuration: ScrollTransitionConfiguration, shown: Double) -> Double {
        let effect = _ScrollEffect(
            effect: { EmptyVisualEffect().opacity($0.isIdentity ? 1 : 0) }, topLeading: configuration, bottomTrailing: configuration, axis: nil)
        let (container, size) = (_ScrollContainer(isHorizontal: false), CGSize(width: 100, height: 250))
        let (last, first) = (250 - shown, shown - 100)
        let values = [last, first].map { effect.at(CGRect(x: 0, y: $0, width: 100, height: 100), in: container, size).effect._recordedOpacity ?? 1 }
        #expect(abs(values[0] - values[1]) < 1e-9, "both edges are alike")
        return values[0]
    }

    @Test("They are where SwiftUI has them on macOS 27")
    func measured() {
        let linear = ScrollTransitionConfiguration.interactive(timingCurve: .linear)
        let expected: [(ScrollTransitionConfiguration, [Double: Double])] = [
            (.interactive, [22.5: 0.11, 47.5: 0.46, 72.5: 0.84, 100: 1]),
            (linear, [2.5: 0.02, 47.5: 0.47, 97.5: 0.98]),
            (linear.threshold(.visible(0.5)), [22.5: 0.45, 47.5: 0.95, 52.5: 1]),
            (linear.threshold(.centered), [47.5: 0.27, 147.5: 0.84]),
            (linear.threshold(.hidden), [2.5: 0, 97.5: 0]),
            (linear.threshold(.hidden.interpolated(towards: .visible, amount: 0.5)), [22.5: 0.45, 52.5: 1]),
            (linear.threshold(.visible.inset(by: 20)), [97.5: 0.81, 117.5: 0.98]),
            (linear.threshold(.visible(0.5).inset(by: -20)), [12.5: 0.42, 32.5: 1]),
            (.animated, [47.5: 0, 52.5: 1]),
            (.animated.threshold(.visible), [97.5: 0, 100: 1]),
            (.animated.threshold(.visible(0.3)), [27.5: 0, 32.5: 1]),
            (.identity, [2.5: 1]),
        ]
        for (index, (configuration, values)) in expected.enumerated() {
            for (shown, value) in values {
                let found = opacity(configuration, shown: shown)
                #expect(abs(found - value) < 0.02, "\(index): \(found), not \(value), with \(shown) in view")
            }
        }
    }

    @Test("Each edge has its own")
    func edges() {
        let effect = _ScrollEffect(effect: { EmptyVisualEffect().opacity($0.isIdentity ? 1 : 0) }, topLeading: .identity, bottomTrailing: .animated, axis: .horizontal)
        let (container, size) = (_ScrollContainer(isHorizontal: false), CGSize(width: 200, height: 250))
        func phase(_ x: Double) -> ScrollTransitionPhase { effect.at(CGRect(x: x, y: 0, width: 100, height: 100), in: container, size).phase }
        #expect(phase(-90) == .identity && phase(190) == .bottomTrailing && phase(140) == .identity)
    }
}
