import Foundation
@testable import TepAndroid
@testable import TepCore
import Testing

/// strata-s9l9.2: what is known of a window before anything is in it costs no second pass.
@Suite("The first screen is made once")
@MainActor
struct FirstScreenOnceTests {
    private final class Counter { var bodies = 0 }

    private struct Page: View {
        let counter: Counter
        @Environment(\.horizontalSizeClass) private var width
        @Environment(\.colorScheme) private var scheme
        @Environment(\.dynamicTypeSize) private var typeSize
        @Environment(\.accessibilityReduceMotion) private var reducesMotion

        var body: some View {
            counter.bodies += 1
            return Text(verbatim: "\(width == .compact) \(scheme == .dark) \(typeSize > .large) \(reducesMotion)")
        }
    }

    @Test("An Android window's size, theme and settings are there in the first pass")
    func once() throws {
        let registry = TepAndroidSessionRegistry.shared, counter = Counter()
        let settings: Int32 = 2 + 256 * 150
        registry.prepareWindow(
            scene: nil, value: nil, opensWindows: false,
            traits: .init(size: CGSize(width: 390, height: 800), isDark: true, accessibility: settings))
        let id = registry.createSession { Page(counter: counter) }
        defer {
            _ = registry.setAccessibilityJSON(sessionID: id, 0)
            registry.destroySession(id: id)
        }
        let json = try #require(registry.drainBatchJSON(sessionID: id))
        #expect(json.contains("true true true true"))
        // The host tells all of it again when it shows.
        _ = registry.setColorSchemeJSON(sessionID: id, isDark: true)
        _ = registry.setAccessibilityJSON(sessionID: id, settings)
        _ = registry.setViewportSizeJSON(sessionID: id, width: 390, height: 800)
        #expect(counter.bodies == 1)

        // They are for one window only.
        let other = Counter(), second = registry.createSession { Page(counter: other) }
        defer { registry.destroySession(id: second) }
        #expect(try #require(registry.drainBatchJSON(sessionID: second)).contains("false false false false"))
    }

    struct Level<Value>: View {
        nonisolated(unsafe) var value: Value
        var body: some View { Text(verbatim: "\(value)") }
    }

    @Test("An app's generic view can be animated for some types only, whichever comes first")
    func animatableForSome() {
        #expect(!SameInputs.isAnimatable(Level<String>.self))
        #expect(SameInputs.isAnimatable(Level<Double>.self))
        #expect(!SameInputs.isAnimatable(Level<String>.self))
        #expect(!SameInputs.isAnimatable(Text.self) && !SameInputs.isAnimatable(VStack<Text>.self))
        #expect(SameInputs.isAnimatable(_FilledShapeView<Circle>.self) && SameInputs.isAnimatable(Circle.self))
        #expect(SameInputs.isBuiltin(VStack<Text>.self) && !SameInputs.isBuiltin(Level<String>.self))
    }
}

extension FirstScreenOnceTests.Level: Animatable where Value: VectorArithmetic {
    nonisolated var animatableData: Value {
        get { value }
        set { value = newValue }
    }
}
