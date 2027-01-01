import Testing
@testable import TepCore

/// Labels in a phone's bar show their icon, as on iPhone.
@MainActor
@Suite("Labels in bars")
struct BarLabelTests {
    private struct Page: View {
        var body: some View {
            Text("Page").toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu { Button("Paste", systemImage: "clipboard") {} } label: { Label("Import", systemImage: "square.and.arrow.down") }
                }
                ToolbarItem(placement: .primaryAction) { Menu("Sort", systemImage: "arrow.up.arrow.down") { Text("By name") } }
                ToolbarItem(placement: .primaryAction) { Button("Add", systemImage: "plus") {} }
                ToolbarItem(placement: .primaryAction) { Label("Star", systemImage: "star").labelStyle(.titleAndIcon) }
                ToolbarItem(placement: .primaryAction) { Label("Odd", systemImage: "no.such.symbol") }
            }
        }
    }

    private func words(_ labels: _BarLabels) -> Set<String> {
        let backend = MockBackend(autoFlush: true)
        var environment = EnvironmentValues()
        environment._barLabels = labels
        let reconciler = Reconciler(backend: backend, environment: environment)
        reconciler.mount(Page())
        defer { reconciler.unmount() }
        return Set(backend.widgets.values.flatMap { [$0.descriptor.properties.title, $0.descriptor.properties.text] }.compactMap { $0 }.filter { !$0.isEmpty })
    }

    @Test("Only icons show in a phone's bar, unless there is a style or no icon. Menus keep their words")
    func labels() {
        #expect(words(.icons) == ["Page", "Paste", "By name", "Star", "Odd"])
        #expect(words(.asWritten) == ["Page", "Import", "Paste", "Sort", "By name", "Add", "Star", "Odd"])
    }

    @Test("In a toolbar, toggles are buttons and pickers don't show their labels")
    func controls() throws {
        struct Page: View {
            @State private var isOn = false
            @State private var choice = 0
            var body: some View {
                VStack { Toggle("Outside", isOn: $isOn) }.toolbar {
                    ToolbarItem { Toggle("Info", isOn: $isOn) }
                    ToolbarItem { Toggle("Power", isOn: $isOn).toggleStyle(.switch) }
                    ToolbarItem { Picker("View", selection: $choice) { Text("List").tag(0); Text("Columns").tag(1) } }
                }
            }
        }
        let backend = MockBackend(autoFlush: true)
        let reconciler = Reconciler(backend: backend)
        reconciler.mount(Page())
        defer { reconciler.unmount() }
        func properties(_ kind: WidgetKind, _ title: String) -> WidgetProperties? {
            backend.findWidgets { $0.descriptor.kind == kind && $0.descriptor.properties.title == title }.first?.descriptor.properties
        }
        #expect(properties(.toggle, "Info")?.toggleStyleName == "button")
        #expect(properties(.toggle, "Power")?.toggleStyleName == "switch")
        let outside = try #require(properties(.toggle, "Outside"))
        #expect(outside.toggleStyleName == nil)
        #expect(properties(.picker, "View")?.labelsHidden == true)
    }
}
