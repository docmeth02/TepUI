import Foundation
import Testing
@testable import TepCore

private struct HeightKey: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value = max(value, nextValue()) }
}

@propertyWrapper
private struct Counter: DynamicProperty {
    @State private var count = 0
    var wrappedValue: Int {
        get { count }
        nonmutating set { count = newValue }
    }
}

private struct Child: View {
    @State private var height = 1
    var body: some View {
        Button("Grow \(height)") { height += 1 }.preference(key: HeightKey.self, value: height)
    }
}

private struct Parent: View {
    @State private var seen = 0
    var body: some View {
        VStack {
            Text("seen \(seen)")
            VStack { Child() }
        }
        .onPreferenceChange(HeightKey.self) { seen = $0 }
    }
}

private struct CounterView: View {
    @Counter private var counter
    var body: some View { Button("Count \(counter)") { counter += 1 } }
}

@propertyWrapper
private struct Scheme: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    var wrappedValue: String { scheme == .dark ? "dark" : "light" }
}

private struct SchemeView: View {
    @Scheme private var scheme
    var body: some View { Text(scheme) }
}

@propertyWrapper
private struct Updated: DynamicProperty {
    final class Box { var updates = 0 }
    let box = Box()
    var wrappedValue: Int { box.updates }
    mutating func update() { box.updates += 1 }
}

private struct UpdatedView: View {
    @Updated private var updates
    var body: some View { Text("updates \(updates)") }
}

@Suite("Preferences and dynamic properties") @MainActor
struct DynamicPropertyTests {
    private func mount<V: View>(_ view: V) -> (Reconciler, MockBackend) {
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(view)
        return (reconciler, backend)
    }

    @Test("A preference changed by a descendant's own state reaches the ancestor")
    func descendantPreference() throws {
        let (reconciler, backend) = mount(Parent())
        reconciler.flushIfNeeded()
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "seen 1")
        backend.tap(try #require(backend.findFirst(kind: .button)).handle)
        reconciler.flushIfNeeded()
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "seen 2")
    }

    @Test("State inside a custom property wrapper updates the view and survives")
    func wrapperState() throws {
        let (reconciler, backend) = mount(CounterView())
        for expected in ["Count 1", "Count 2"] {
            backend.tap(try #require(backend.findFirst(kind: .button)).handle)
            reconciler.flushIfNeeded()
            #expect(backend.findFirst(kind: .button)?.descriptor.properties.title == expected)
        }
    }

    @Test("Environment inside a custom property wrapper is the view's")
    func wrapperEnvironment() {
        let (_, backend) = mount(SchemeView().environment(\.colorScheme, .dark))
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "dark")
    }

    @Test("A wrapper's own update() runs before the body")
    func wrapperUpdate() {
        let (_, backend) = mount(UpdatedView())
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "updates 1")
    }

    @Test("An overlay made from a preference follows a descendant's own state")
    func overlayPreference() throws {
        let (reconciler, backend) = mount(
            VStack { Child() }.overlayPreferenceValue(HeightKey.self) { Text("over \($0)") }
        )
        backend.tap(try #require(backend.findFirst(kind: .button)).handle)
        reconciler.flushIfNeeded()
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "over 2")
    }

    private struct PlainView: View {
        let title: String
        let count: Int
        let optionalLabel: String?
        var body: some View { Text("\(title): \(count)") }
    }

    private final class EnvModel: TepCombine.ObservableObject {
        @TepCombine.Published var label = "initial"
    }

    private struct NestedProperty: DynamicProperty {
        @Counter var counter
        @Environment(\.colorScheme) var scheme
        @Updated var updated
    }

    private struct MixedDynamicView: View {
        let prefix: String
        @State private var local = 10
        @Environment(\.colorScheme) private var scheme
        @EnvironmentObject private var model: EnvModel
        var nested = NestedProperty()
        var optionalWrapper: Updated?
        var existentialWrapper: any DynamicProperty

        var body: some View {
            VStack {
                Text("\(prefix)|\(local)|\(scheme == .dark ? "dark" : "light")|\(model.label)|\(nested.counter)|\(nested.updated)|\(optionalWrapper?.wrappedValue ?? -1)")
                Button("Inc") {
                    local += 1
                    nested.counter += 1
                }
            }
        }
    }

    @Test("DynamicPropertyLayout caches zero-property views as .none and installs mixed/nested/optional/existential dynamic properties accurately")
    func cachedDynamicPropertyLayoutParity() throws {
        if case .none = DynamicPropertyLayout.plan(of: PlainView.self) {
            // Expected fast path
        } else {
            Issue.record("Expected PlainView with zero dynamic properties to cache as .none")
        }

        if case .fields(let fields) = DynamicPropertyLayout.plan(of: MixedDynamicView.self) {
            // local (@State), scheme (@Environment), model (@EnvironmentObject), nested, optionalWrapper, existentialWrapper
            #expect(fields.count == 6)
        } else {
            Issue.record("Expected MixedDynamicView to cache as .fields")
        }

        let envModel = EnvModel()
        let optUpdated = Updated()
        let existentialUpdated = Updated()
        let (reconciler, backend) = mount(
            MixedDynamicView(
                prefix: "A",
                optionalWrapper: optUpdated,
                existentialWrapper: existentialUpdated
            )
            .environment(\.colorScheme, .dark)
            .environmentObject(envModel)
        )
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "A|10|dark|initial|0|1|1")
        #expect(existentialUpdated.wrappedValue == 1)

        // Tap button: updates both @State and nested @Counter (@State inside DynamicProperty)
        backend.tap(try #require(backend.findFirst(kind: .button)).handle)
        reconciler.flushIfNeeded()
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "A|11|dark|initial|1|2|2")
        #expect(existentialUpdated.wrappedValue == 2)

        // EnvironmentObject mutation triggers re-evaluation and preserves state slots
        envModel.label = "changed"
        reconciler.flushIfNeeded()
        #expect(backend.findFirst(kind: .text)?.descriptor.properties.text == "A|11|dark|changed|1|3|3")
    }
}
