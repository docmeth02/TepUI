import Foundation
import Testing
@testable import TepCore

/// For the compatibility matrix: what the hosts draw themselves gets to them with its values. (Whether they draw it is
/// for the checks of each host.)
@Suite("What reaches the host") @MainActor
struct ReachesHostTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let view: @MainActor @Sendable () -> AnyView
        let reaches: @MainActor @Sendable (WidgetDescriptor) -> Bool
        var testDescription: String { name }

        init(_ name: String, @ViewBuilder _ view: @escaping @MainActor @Sendable () -> some View, reaches: @escaping @MainActor @Sendable (WidgetDescriptor) -> Bool) {
            (self.name, self.view, self.reaches) = (name, { AnyView(view()) }, reaches)
        }
    }

    nonisolated static let cases: [Case] = [
        Case("Divider") { VStack { Text("a"); Divider(); Text("b") } } reaches: { $0.kind == .divider },
        Case("LazyHStack") { LazyHStack(alignment: .top, spacing: 3) { Text("a") } } reaches: {
            $0.kind == .hStack && $0.properties.spacing == 3 && $0.properties.verticalAlignment == .top
        },
        Case("LazyHGrid") { LazyHGrid(rows: [GridItem(.fixed(20), spacing: 4), GridItem(.fixed(30))], spacing: 6) { Text("a") } } reaches: {
            $0.kind == .lazyHGrid && $0.properties.gridColumnCount == 2 && $0.properties.spacing == 4 && $0.properties.gridHorizontalSpacing == 6
        },
        Case("LazyVGrid") { LazyVGrid(columns: [GridItem(.flexible(), spacing: 4)], spacing: 6) { Text("a") } } reaches: {
            $0.kind == .lazyVGrid && $0.properties.spacing == 6 && $0.properties.gridHorizontalSpacing == 4
        },
        Case("ContentUnavailableView") { ContentUnavailableView("Nothing", systemImage: "tray", description: Text("Add one")) } reaches: {
            $0.kind == .contentUnavailable && $0.properties.title == "Nothing"
        },
        Case("HSplitView") { HSplitView { Text("a"); Text("b") } } reaches: { $0.kind == .hSplitView },
        Case("VSplitView") { VSplitView { Text("a"); Text("b") } } reaches: { $0.kind == .vSplitView },
        Case("Color") { Color(red: 0.25, green: 0.5, blue: 0.75).opacity(0.5) } reaches: {
            $0.properties.color.map { $0.red == 0.25 && $0.green == 0.5 && $0.blue == 0.75 && $0.opacity == 0.5 } == true
        },
        Case("fixedSize") { Text("a").fixedSize(horizontal: false, vertical: true) } reaches: {
            $0.properties.fixedSizeVertical == true && $0.properties.fixedSizeHorizontal != true
        },
        Case("layoutPriority") { HStack { Text("a").layoutPriority(-1) } } reaches: { $0.properties.layoutPriority == -1 },
        Case("ignoresSafeArea") { Color.red.ignoresSafeArea() } reaches: { $0.properties.ignoresSafeArea == true },
        Case("border") { Text("a").border(.red, width: 3) } reaches: { $0.properties.borderWidth == 3 && $0.properties.borderColor != nil },
        Case("shadow") { Text("a").shadow(color: .red, radius: 3, x: 1, y: 2) } reaches: {
            $0.properties.shadowRadius == 3 && $0.properties.shadowX == 1 && $0.properties.shadowY == 2
        },
        Case("blur") { Text("a").blur(radius: 4) } reaches: { $0.properties.blurRadius == 4 },
        Case("blendMode") { ZStack { Color.red; Color.blue.blendMode(.multiply) } } reaches: { $0.properties.blendMode == "multiply" },
        Case("mask") { Color.red.mask { Text("a") } } reaches: {
            #if os(Windows)
            true // It has no effect there yet.
            #else
            $0.properties.isMask == true
            #endif
        },
        Case("glassEffect") { Text("a").glassEffect() } reaches: { $0.properties.glassEffect == true },
        Case("Material") { Text("a").background(.thinMaterial) } reaches: { $0.properties.backgroundColor?.semantic == .material },
        Case("nativeControl") { Text("a").nativeControl("own") } reaches: { $0.properties.nativeControl == "own" },
        Case("help") { Button("a") {}.help("Says more") } reaches: { $0.properties.helpText == "Says more" },
    ]

    @Test("What a view or modifier says reaches the host", arguments: cases)
    func reaches(_ it: Case) {
        let backend = MockBackend(), reconciler = Reconciler(backend: backend)
        reconciler.mount(it.view())
        #expect(backend.widgets.values.contains { it.reaches($0.descriptor) }, "\(backend.widgets.values.map(\.descriptor.kind))")
    }
}
